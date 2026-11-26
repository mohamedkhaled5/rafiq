import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/surah_audio/data/surah_reciters.dart';

enum SurahRepeat { loopAll, stopAtEnd, repeatOne }

class SurahTrack {
  const SurahTrack({required this.reciter, required this.surah, required this.surahName});
  final String reciter;
  final int surah;
  final String surahName;
  String get reciterName => surahReciterNames[reciter] ?? reciter;
}

/// Tells the ayah-by-ayah player in the Mushaf to pause when a surah starts.
final ValueNotifier<int> stopMiniPlayerSignal = ValueNotifier<int>(0);

class SurahAudioService {
  static SurahAudioHandler? handler;
  static String? initError;

  /// Starts the background audio service. Never throws: if the Android setup
  /// is missing, the rest of the app works and the surah player says so.
  static Future<void> init() async {
    try {
      handler = await AudioService.init(
        builder: () => SurahAudioHandler(),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.rafiq.surah_audio',
          androidNotificationChannelName: 'تلاوة السور',
          androidNotificationOngoing: false,
          androidStopForegroundOnPause: false,
        ),
      );
    } catch (e) {
      initError = '$e';
      debugPrint('SurahAudioService init failed: $e');
    }
  }
}

class SurahAudioHandler extends BaseAudioHandler with SeekHandler {
  SurahAudioHandler() {
    _player.playbackEventStream.listen(_broadcast, onError: (Object e, StackTrace s) {
      debugPrint('surah player error: $e');
    });
    _player.processingStateStream.listen((s) {
      if (s == ProcessingState.completed) _onCompleted();
    });
    _player.durationStream.listen((d) {
      final item = mediaItem.value;
      if (d != null && item != null && item.duration != d) mediaItem.add(item.copyWith(duration: d));
    });
  }

  final AudioPlayer _player = AudioPlayer();
  AudioPlayer get player => _player;

  final ValueNotifier<SurahRepeat> repeatMode = ValueNotifier(SurahRepeat.stopAtEnd);
  final ValueNotifier<SurahTrack?> currentTrack = ValueNotifier(null);
  final ValueNotifier<String?> error = ValueNotifier(null);

  List<SurahTrack> _tracks = const [];
  int _index = 0;
  bool _handlingEnd = false;

  Future<void> playQueue(List<SurahTrack> tracks, int start) async {
    if (tracks.isEmpty) return;
    _tracks = tracks;
    _index = start.clamp(0, tracks.length - 1).toInt();
    stopMiniPlayerSignal.value++;
    await _playCurrent();
  }

  Future<void> _playCurrent() async {
    final t = _tracks[_index];
    currentTrack.value = t;
    error.value = null;
    mediaItem.add(MediaItem(
      id: '${t.reciter}/${t.surah}',
      title: 'سورة ${t.surahName}',
      artist: t.reciterName,
      album: 'رفيق',
    ));
    try {
      final local = await DownloadManager.instance.localSurahPath(t.reciter, t.surah);
      if (local != null) {
        await _player.setFilePath(local);
      } else {
        await _player.setUrl(surahFileUrl(t.reciter, t.surah));
      }
      unawaited(_player.play());
    } catch (e) {
      error.value = 'تعذر تشغيل هذه السورة. تحقق من الاتصال أو اختر قارئًا آخر.';
      debugPrint('surah play failed: $e');
    }
  }

  Future<void> _onCompleted() async {
    if (_handlingEnd || _tracks.isEmpty) return;
    _handlingEnd = true;
    try {
      switch (repeatMode.value) {
        case SurahRepeat.repeatOne:
          await _player.seek(Duration.zero);
          unawaited(_player.play());
        case SurahRepeat.loopAll:
          _index = (_index + 1) % _tracks.length;
          await _playCurrent();
        case SurahRepeat.stopAtEnd:
          if (_index < _tracks.length - 1) {
            _index++;
            await _playCurrent();
          } else {
            await _player.pause();
          }
      }
    } finally {
      _handlingEnd = false;
    }
  }

  void _broadcast(PlaybackEvent event) {
    final playing = _player.playing;
    playbackState.add(playbackState.value.copyWith(
      controls: [
        MediaControl.skipToPrevious,
        if (playing) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
        MediaControl.stop,
      ],
      systemActions: const {MediaAction.seek, MediaAction.seekForward, MediaAction.seekBackward},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: const {
        ProcessingState.idle: AudioProcessingState.idle,
        ProcessingState.loading: AudioProcessingState.loading,
        ProcessingState.buffering: AudioProcessingState.buffering,
        ProcessingState.ready: AudioProcessingState.ready,
        ProcessingState.completed: AudioProcessingState.completed,
      }[_player.processingState]!,
      playing: playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: _index,
    ));
  }

  @override
  Future<void> play() async {
    stopMiniPlayerSignal.value++;
    unawaited(_player.play());
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }

  @override
  Future<void> skipToNext() async {
    if (_tracks.isEmpty) return;
    if (_index < _tracks.length - 1) {
      _index++;
    } else if (repeatMode.value == SurahRepeat.loopAll) {
      _index = 0;
    } else {
      return;
    }
    await _playCurrent();
  }

  @override
  Future<void> skipToPrevious() async {
    if (_tracks.isEmpty) return;
    if (_player.position > const Duration(seconds: 3) || _index == 0) {
      await _player.seek(Duration.zero);
      return;
    }
    _index--;
    await _playCurrent();
  }
}
