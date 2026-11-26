import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rafiq/features/audio/domain/quran_reciters.dart';
import 'package:rafiq/features/surah_audio/data/surah_reciters.dart';

class TafsirInfo {
  const TafsirInfo(this.id, this.name, this.approxDownloadMb, this.approxRawMb);
  final String id;
  final String name;

  /// Measured from the live API (gzip download size), shown before downloading.
  final double approxDownloadMb;

  /// Measured raw JSON size, only used to draw the progress bar.
  final double approxRawMb;
}

class SurahAudioState {
  const SurahAudioState({this.done = false, this.files = 0, this.bytes = 0});
  final bool done;
  final int files;
  final int bytes;
  bool get partial => !done && files > 0;
}

/// Downloads offline tafsir and reciter audio into the app folder.
/// Runs inside the app process, so it keeps going when the user leaves the
/// downloads screen (it does not survive the app being closed by Android).
class DownloadManager extends ChangeNotifier {
  DownloadManager._();
  static final DownloadManager instance = DownloadManager._();

  static const surahCounts = [7,286,200,176,120,165,206,75,129,109,123,111,43,52,99,128,111,110,98,135,112,78,118,64,77,227,93,88,69,60,34,30,73,54,45,83,182,88,75,85,54,53,89,59,37,35,38,29,18,45,60,49,62,55,78,96,29,22,24,13,14,11,11,18,12,12,30,52,52,44,28,28,20,56,40,31,50,40,46,42,29,19,36,25,22,17,19,26,30,20,15,21,11,8,8,19,5,8,8,11,11,8,3,9,5,4,7,3,6,3,5,4,5,6];

  static const tafsirs = [
    TafsirInfo('ar.muyassar', 'التفسير الميسر', 0.67, 3.25),
    TafsirInfo('ar.jalalayn', 'تفسير الجلالين', 0.68, 2.66),
    TafsirInfo('ar.baghawi', 'تفسير البغوي', 2.18, 8.38),
    TafsirInfo('ar.waseet', 'التفسير الوسيط', 4.98, 18.33),
    TafsirInfo('ar.qurtubi', 'تفسير القرطبي', 5.49, 20.47),
    TafsirInfo('ar.miqbas', 'تنوير المقباس', 8.35, 28.73),
  ];

  static const reciters = quranReciters;

  static const _bitrateOrder = [128, 64, 48, 40, 32, 192];
  static const _audioBase = 'https://cdn.islamic.network/quran/audio';

  static int firstGlobal(int surah) {
    var total = 1;
    for (var i = 0; i < surah - 1; i++) {
      total += surahCounts[i];
    }
    return total;
  }

  static int surahOfGlobal(int global) {
    var remaining = global;
    for (var i = 0; i < surahCounts.length; i++) {
      if (remaining <= surahCounts[i]) return i + 1;
      remaining -= surahCounts[i];
    }
    return 114;
  }

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 20),
    receiveTimeout: const Duration(seconds: 60),
  ));
  CancelToken _cancel = CancelToken();
  Directory? _root;
  Future<void>? _initFuture;

  bool wifiOnly = false;
  bool waitingForWifi = false;

  /// Progress of running items: key "a:reciter:surah" or "t:edition".
  /// null value = running with unknown progress.
  final Map<String, double?> progress = {};
  final Set<String> queued = {};
  final Map<String, String> errors = {};
  final Map<String, Map<int, SurahAudioState>> audioState = {};
  final Map<String, int> tafsirBytes = {};
  final Map<String, Map<int, int>> surahSizes = {};
  final Set<String> computingSizes = {};
  final Map<String, int> _bitrate = Map<String, int>.of(reciterBitrates);
  final Map<String, List<String>> _tafsirCache = {};
  final List<Future<void> Function()> _jobs = [];
  bool _running = false;

  bool get busy => _running || _jobs.isNotEmpty;

  Future<Directory> root() async {
    final r = _root;
    if (r != null) return r;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/offline');
    await dir.create(recursive: true);
    return _root = dir;
  }

  Future<void> init() => _initFuture ??= _init();

  Future<void> _init() async {
    try {
      final f = File('${(await root()).path}/settings.json');
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString());
        if (j is Map) wifiOnly = j['wifiOnly'] == true;
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> setWifiOnly(bool v) async {
    wifiOnly = v;
    notifyListeners();
    try {
      final f = File('${(await root()).path}/settings.json');
      await f.writeAsString(jsonEncode({'wifiOnly': v}));
    } catch (_) {}
  }

  Future<bool> _allowed() async {
    if (!wifiOnly) return true;
    final c = await Connectivity().checkConnectivity();
    return c.contains(ConnectivityResult.wifi) || c.contains(ConnectivityResult.ethernet);
  }

  /// With "Wi-Fi only" on, waits (before every file) until Wi-Fi is back.
  Future<void> _waitAllowed() async {
    while (!await _allowed()) {
      if (_cancel.isCancelled) throw DioException.requestCancelled(requestOptions: RequestOptions(), reason: 'cancel');
      if (!waitingForWifi) {
        waitingForWifi = true;
        notifyListeners();
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    if (waitingForWifi) {
      waitingForWifi = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------- queue

  void _enqueue(String key, Future<void> Function() job) {
    if (queued.contains(key) || progress.containsKey(key)) return;
    queued.add(key);
    errors.remove(key);
    _jobs.add(() async {
      queued.remove(key);
      progress[key] = 0;
      notifyListeners();
      try {
        await job();
      } catch (e) {
        if (!_cancel.isCancelled) errors[key] = 'تعذر التحميل. تأكد من الاتصال وحاول مرة أخرى.';
        debugPrint('download $key failed: $e');
      } finally {
        progress.remove(key);
        notifyListeners();
      }
    });
    notifyListeners();
    _pump();
  }

  Future<void> _pump() async {
    if (_running) return;
    _running = true;
    try {
      while (_jobs.isNotEmpty) {
        final job = _jobs.removeAt(0);
        await job();
      }
    } finally {
      _running = false;
      waitingForWifi = false;
      notifyListeners();
    }
  }

  /// Stops everything that is running or waiting. Files already finished stay.
  void cancelAll() {
    _cancel.cancel();
    _jobs.clear();
    queued.clear();
    _cancel = CancelToken();
    notifyListeners();
  }

  // ---------------------------------------------------------------- audio

  Future<Directory> _surahDir(String reciter, int surah) async =>
      Directory('${(await root()).path}/audio/$reciter/$surah');

  Future<String?> localAyahPath(String reciter, int global) async {
    try {
      final dir = await _surahDir(reciter, surahOfGlobal(global));
      final f = File('${dir.path}/$global.mp3');
      if (await f.exists() && await f.length() > 0) return f.path;
    } catch (_) {}
    return null;
  }

  Future<void> refreshAudio(String reciter) async {
    final map = <int, SurahAudioState>{};
    for (var s = 1; s <= 114; s++) {
      final dir = await _surahDir(reciter, s);
      if (!await dir.exists()) continue;
      var files = 0, bytes = 0;
      var done = false;
      await for (final e in dir.list()) {
        if (e is! File) continue;
        final name = e.path.split('/').last;
        if (name == '.done') {
          done = true;
        } else if (name.endsWith('.mp3')) {
          files++;
          bytes += await e.length();
        }
      }
      if (files > 0 || done) map[s] = SurahAudioState(done: done, files: files, bytes: bytes);
    }
    audioState[reciter] = map;
    notifyListeners();
  }

  void downloadSurahs(String reciter, Iterable<int> surahs) {
    for (final s in surahs) {
      final st = audioState[reciter]?[s];
      if (st != null && st.done) continue;
      _enqueue('a:$reciter:$s', () => _audioSurah(reciter, s));
    }
  }

  Future<void> _audioSurah(String reciter, int surah) async {
    final dir = await _surahDir(reciter, surah);
    final marker = File('${dir.path}/.done');
    if (await marker.exists()) return;
    await dir.create(recursive: true);
    final key = 'a:$reciter:$surah';
    final first = firstGlobal(surah);
    final n = surahCounts[surah - 1];
    var finished = 0;
    var next = 0;
    Future<void> worker() async {
      while (next < n) {
        final g = first + next;
        next++;
        await _fetchAyah(reciter, g, dir);
        finished++;
        progress[key] = finished / n;
        notifyListeners();
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) worker()]);
    await marker.writeAsString('1');
    await refreshAudio(reciter);
  }

  Future<void> _fetchAyah(String reciter, int global, Directory dir) async {
    final file = File('${dir.path}/$global.mp3');
    if (await file.exists() && await file.length() > 0) return;
    final first = _bitrate[reciter] ?? 128;
    final order = [first, ..._bitrateOrder.where((b) => b != first)];
    Object? last;
    for (final b in order) {
      for (var attempt = 0; attempt < 2; attempt++) {
        await _waitAllowed();
        try {
          final part = '${file.path}.part';
          await _dio.download('$_audioBase/$b/$reciter/$global.mp3', part, cancelToken: _cancel);
          await File(part).rename(file.path);
          _bitrate[reciter] = b;
          return;
        } on DioException catch (e) {
          last = e;
          if (e.type == DioExceptionType.cancel) rethrow;
          final code = e.response?.statusCode;
          if (code == 403 || code == 404) break; // this bitrate does not exist
        }
      }
    }
    throw last ?? StateError('audio');
  }

  /// Deletes the whole surah of this reciter (all its ayah files together).
  Future<void> deleteSurah(String reciter, int surah) async {
    final key = 'a:$reciter:$surah';
    if (progress.containsKey(key) || queued.contains(key)) return;
    final dir = await _surahDir(reciter, surah);
    if (await dir.exists()) await dir.delete(recursive: true);
    await refreshAudio(reciter);
  }

  // ---------------------------------------------------------------- sizes

  /// Exact size of every surah for this reciter, measured once from the server
  /// (size of each ayah file, no audio downloaded) and kept in a cache file.
  Future<void> computeSizes(String reciter) async {
    if (computingSizes.contains(reciter)) return;
    computingSizes.add(reciter);
    notifyListeners();
    try {
      final cacheFile = File('${(await root()).path}/sizes_$reciter.json');
      final sizes = surahSizes[reciter] ??= {};
      if (sizes.isEmpty && await cacheFile.exists()) {
        final j = jsonDecode(await cacheFile.readAsString());
        if (j is Map) {
          j.forEach((k, v) {
            final s = int.tryParse(k.toString());
            if (s != null && v is num) sizes[s] = v.toInt();
          });
        }
      }
      for (var s = 1; s <= 114; s++) {
        if (sizes.containsKey(s)) continue;
        final first = firstGlobal(s);
        final n = surahCounts[s - 1];
        var total = 0;
        var next = 0;
        var failed = false;
        Future<void> worker() async {
          while (next < n && !failed) {
            final g = first + next;
            next++;
            final len = await _headLength(reciter, g);
            if (len == null) {
              failed = true;
              return;
            }
            total += len;
          }
        }

        await Future.wait([for (var i = 0; i < 8; i++) worker()]);
        if (failed) break; // no internet: try again next time
        sizes[s] = total;
        notifyListeners();
      }
      await cacheFile.writeAsString(jsonEncode({for (final e in sizes.entries) '${e.key}': e.value}));
    } catch (e) {
      debugPrint('computeSizes failed: $e');
    } finally {
      computingSizes.remove(reciter);
      notifyListeners();
    }
  }

  Future<int?> _headLength(String reciter, int global) async {
    final first = _bitrate[reciter] ?? 128;
    final order = [first, ..._bitrateOrder.where((b) => b != first)];
    for (final b in order) {
      try {
        final r = await _dio.head('$_audioBase/$b/$reciter/$global.mp3');
        final len = int.tryParse(r.headers.value('content-length') ?? '');
        if (len != null) {
          _bitrate[reciter] = b;
          return len;
        }
      } on DioException catch (e) {
        final code = e.response?.statusCode;
        if (code == 403 || code == 404) continue;
        return null;
      }
    }
    return null;
  }

  // ------------------------------------------------- whole-surah files

  /// reciter -> surah -> bytes on the device (one mp3 per surah).
  final Map<String, Map<int, int>> surahFileBytes = {};

  /// reciter -> surah -> size on the server (HEAD request, nothing downloaded).
  final Map<String, Map<int, int>> surahFileSizes = {};
  final Set<String> computingSurahFileSizes = {};

  Future<Directory> _surahFilesDir(String reciter) async =>
      Directory('${(await root()).path}/surah_audio/$reciter');

  Future<String?> localSurahPath(String reciter, int surah) async {
    try {
      final f = File('${(await _surahFilesDir(reciter)).path}/$surah.mp3');
      if (await f.exists() && await f.length() > 0) return f.path;
    } catch (_) {}
    return null;
  }

  Future<void> refreshSurahFiles(String reciter) async {
    final map = <int, int>{};
    final dir = await _surahFilesDir(reciter);
    if (await dir.exists()) {
      await for (final e in dir.list()) {
        if (e is! File || !e.path.endsWith('.mp3')) continue;
        final n = int.tryParse(e.path.split('/').last.replaceAll('.mp3', ''));
        if (n != null) map[n] = await e.length();
      }
    }
    surahFileBytes[reciter] = map;
    notifyListeners();
  }

  /// Reciters that have at least one whole-surah file on the device.
  Future<List<String>> recitersWithSurahFiles() async {
    final base = Directory('${(await root()).path}/surah_audio');
    final out = <String>[];
    if (!await base.exists()) return out;
    await for (final e in base.list()) {
      if (e is! Directory) continue;
      final id = e.path.split('/').last;
      var has = false;
      await for (final f in e.list()) {
        if (f is File && f.path.endsWith('.mp3')) {
          has = true;
          break;
        }
      }
      if (has) out.add(id);
    }
    return out;
  }

  void downloadSurahFiles(String reciter, Iterable<int> surahs) {
    for (final s in surahs) {
      if (surahFileBytes[reciter]?.containsKey(s) ?? false) continue;
      _enqueue('s:$reciter:$s', () => _surahFileJob(reciter, s));
    }
  }

  Future<void> _surahFileJob(String reciter, int surah) async {
    final key = 's:$reciter:$surah';
    final dir = await _surahFilesDir(reciter);
    await dir.create(recursive: true);
    final file = File('${dir.path}/$surah.mp3');
    if (await file.exists() && await file.length() > 0) return;
    await _waitAllowed();
    var lastNotify = 0;
    final part = '${file.path}.part';
    await _dio.download(
      surahFileUrl(reciter, surah),
      part,
      cancelToken: _cancel,
      options: Options(receiveTimeout: const Duration(minutes: 10)),
      onReceiveProgress: (received, total) {
        progress[key] = total > 0 ? received / total : null;
        final now = DateTime.now().millisecondsSinceEpoch;
        if (now - lastNotify > 400) {
          lastNotify = now;
          notifyListeners();
        }
      },
    );
    await File(part).rename(file.path);
    await refreshSurahFiles(reciter);
  }

  Future<void> deleteSurahFile(String reciter, int surah) async {
    final key = 's:$reciter:$surah';
    if (progress.containsKey(key) || queued.contains(key)) return;
    final f = File('${(await _surahFilesDir(reciter)).path}/$surah.mp3');
    if (await f.exists()) await f.delete();
    await refreshSurahFiles(reciter);
  }

  Future<void> computeSurahFileSizes(String reciter) async {
    if (computingSurahFileSizes.contains(reciter)) return;
    computingSurahFileSizes.add(reciter);
    notifyListeners();
    try {
      final sizes = surahFileSizes[reciter] ??= {};
      var next = 1;
      var failed = false;
      Future<void> worker() async {
        while (next <= 114 && !failed) {
          final s = next++;
          if (sizes.containsKey(s)) continue;
          try {
            final r = await _dio.head(surahFileUrl(reciter, s));
            final len = int.tryParse(r.headers.value('content-length') ?? '');
            if (len != null) {
              sizes[s] = len;
              notifyListeners();
            }
          } catch (_) {
            failed = true;
          }
        }
      }

      await Future.wait([for (var i = 0; i < 6; i++) worker()]);
    } finally {
      computingSurahFileSizes.remove(reciter);
      notifyListeners();
    }
  }

  // --------------------------------------------------------------- tafsir

  Future<File> _tafsirFile(String id) async => File('${(await root()).path}/tafsir/$id.json');

  Future<void> refreshTafsir() async {
    tafsirBytes.clear();
    for (final t in tafsirs) {
      final f = await _tafsirFile(t.id);
      if (await f.exists()) tafsirBytes[t.id] = await f.length();
    }
    notifyListeners();
  }

  void downloadTafsir(String id) {
    if (tafsirBytes.containsKey(id)) return;
    _enqueue('t:$id', () => _tafsirJob(id));
  }

  Future<void> _tafsirJob(String id) async {
    final key = 't:$id';
    final out = await _tafsirFile(id);
    await out.parent.create(recursive: true);
    final raw = File('${out.path}.raw');
    final info = tafsirs.firstWhere((t) => t.id == id);
    final rawBytes = info.approxRawMb * 1000000;
    await _waitAllowed();
    var lastNotify = 0;
    await _dio.download(
      'https://api.alquran.cloud/v1/quran/$id',
      raw.path,
      cancelToken: _cancel,
      onReceiveProgress: (received, total) {
        progress[key] = (received / rawBytes).clamp(0.0, 0.97);
        final now = DateTime.now().millisecondsSinceEpoch;
        if (now - lastNotify > 300) {
          lastNotify = now;
          notifyListeners();
        }
      },
    );
    progress[key] = null; // converting
    notifyListeners();
    final count = await compute(_convertTafsir, [raw.path, out.path]);
    if (await raw.exists()) await raw.delete();
    if (count != 6236) {
      if (await out.exists()) await out.delete();
      throw StateError('tafsir incomplete: $count');
    }
    _tafsirCache.remove(id);
    await refreshTafsir();
  }

  Future<void> deleteTafsir(String id) async {
    if (progress.containsKey('t:$id') || queued.contains('t:$id')) return;
    final f = await _tafsirFile(id);
    if (await f.exists()) await f.delete();
    _tafsirCache.remove(id);
    await refreshTafsir();
  }

  /// Tafsir text of one ayah (global number 1..6236) from the downloaded file,
  /// or null when this tafsir is not downloaded.
  Future<String?> localTafsirText(String id, int global) async {
    try {
      var list = _tafsirCache[id];
      if (list == null) {
        final f = await _tafsirFile(id);
        if (!await f.exists()) return null;
        final j = jsonDecode(await f.readAsString());
        if (j is! List || j.length != 6236) return null;
        list = [for (final e in j) e?.toString() ?? ''];
        _tafsirCache[id] = list;
      }
      final t = list[global - 1];
      return t.isEmpty ? null : t;
    } catch (_) {
      return null;
    }
  }
}

/// Runs in a separate isolate: turns the API response into a compact list of
/// 6236 texts (index = global ayah number - 1), the text unchanged.
Future<int> _convertTafsir(List<String> paths) async {
  final j = jsonDecode(await File(paths[0]).readAsString());
  final surahs = (j['data']['surahs'] as List);
  final texts = List<String?>.filled(6236, null);
  for (final s in surahs) {
    for (final a in (s['ayahs'] as List)) {
      final n = (a['number'] as num).toInt();
      if (n >= 1 && n <= 6236) texts[n - 1] = a['text'] as String;
    }
  }
  final count = texts.where((t) => t != null).length;
  if (count == 6236) await File(paths[1]).writeAsString(jsonEncode(texts));
  return count;
}
