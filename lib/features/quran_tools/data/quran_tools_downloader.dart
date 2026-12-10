// بينزّل الإعراب والتجويد في الخلفية، سورة سورة، مرة واحدة بس.
// قواعده:
// - مابيوقفش القارئ ومابيعرضش أي رسالة خطأ، ولو النت قطع بيسكت ويكمل بعدين.
// - بيكمل من حيث وقف: الملفات اللي اتنزلت بتتخطى، فقفل التطبيق في النص مش مشكلة.
// - بينزل 114 سورة لكل نوع، وبينتظر شوية بين كل طلب علشان ميبقاش تقيل عليهم.
// - بيسجّل نفسه في DownloadManager، فبيبان في صفحة «التحميلات الحالية»
//   بنسبته، وينفع يتوقف من «إيقاف الكل».

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/quran_tools/data/quran_tools_api.dart';
import 'package:rafiq/features/quran_tools/data/quran_tools_store.dart';

class QuranToolsDownloader {
  static bool _running = false;

  /// المفتاح اللي التحميل ده بيتسجل بيه في مدير التحميلات.
  static const String taskId = 'qt:ierab-tajweed';

  /// نص الحالة اللي بيتعرض في شاشة المصادر بس.
  static final ValueNotifier<String> status = ValueNotifier<String>('لسه بيبدأ');

  static const int totalSuras = 114;
  static const Duration _gap = Duration(milliseconds: 350);

  static Future<void> start() async {
    if (_running) return;
    _running = true;
    final manager = DownloadManager.instance;
    manager.trackExternal(
      id: taskId,
      group: DownloadGroup.quranTools,
      title: 'الإعراب والتجويد',
      subtitle: '114 سورة • بيبدأ',
    );
    try {
      await _run(manager);
    } catch (error) {
      debugPrint('QuranToolsDownloader: $error');
      manager.finishExternal(taskId);
    } finally {
      _running = false;
    }
  }

  static Future<void> _run(DownloadManager manager) async {
    var ready = 0;
    var failuresInARow = 0;
    var stopped = false;
    for (var sura = 1; sura <= totalSuras; sura++) {
      if (manager.isCancelRequested(taskId)) {
        stopped = true;
        break;
      }
      final hasIerab =
          await QuranToolsStore.hasSura(QuranToolsStore.ierab, sura);
      final hasTajweed =
          await QuranToolsStore.hasSura(QuranToolsStore.tajweed, sura);
      if (hasIerab && hasTajweed) {
        ready++;
        manager.updateExternal(
          taskId,
          progress: ready / totalSuras,
          subtitle: 'سورة $ready من $totalSuras',
        );
        continue;
      }
      if (!hasIerab) {
        final ok = await _fetchSura(QuranToolsStore.ierab, sura);
        failuresInARow = ok ? 0 : failuresInARow + 1;
        await Future<void>.delayed(_gap);
      }
      if (!hasTajweed) {
        final ok = await _fetchSura(QuranToolsStore.tajweed, sura);
        failuresInARow = ok ? 0 : failuresInARow + 1;
        await Future<void>.delayed(_gap);
      }
      final doneIerab =
          await QuranToolsStore.hasSura(QuranToolsStore.ierab, sura);
      final doneTajweed =
          await QuranToolsStore.hasSura(QuranToolsStore.tajweed, sura);
      if (doneIerab && doneTajweed) ready++;
      status.value = 'بينزل ($ready من $totalSuras سورة)';
      manager.updateExternal(
        taskId,
        progress: ready / totalSuras,
        subtitle: 'سورة $ready من $totalSuras',
      );
      if (failuresInARow >= 6) {
        status.value = 'هيكمل لما النت يرجع';
        manager.finishExternal(taskId, error: 'هيكمل لما النت يرجع');
        return;
      }
    }
    if (stopped) {
      status.value = 'اتوقف';
      manager.finishExternal(taskId);
      return;
    }
    status.value = ready >= totalSuras ? 'جاهز' : 'ناقص $ready من $totalSuras';
    manager.finishExternal(taskId);
  }

  static Future<bool> _fetchSura(String kind, int sura) async {
    try {
      final data = kind == QuranToolsStore.ierab
          ? await QuranToolsApi.instance.fetchIerabSura(sura)
          : await QuranToolsApi.instance.fetchTajweedSura(sura);
      if (data.isEmpty) return false;
      await QuranToolsStore.writeSura(kind, sura, data);
      return true;
    } catch (error) {
      debugPrint('QuranToolsDownloader $kind $sura: $error');
      return false;
    }
  }
}
