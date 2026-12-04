// بينزّل الإعراب والتجويد في الخلفية، سورة سورة، مرة واحدة بس.
// قواعده:
// - مابيوقفش القارئ ومابيعرضش أي رسالة خطأ، ولو النت قطع بيسكت ويكمل بعدين.
// - بيكمل من حيث وقف: الملفات اللي اتنزلت بتتخطى، فقفل التطبيق في النص مش مشكلة.
// - بينزل 114 سورة لكل نوع، وبينتظر شوية بين كل طلب علشان ميبقاش تقيل عليهم.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:rafiq/features/quran_tools/data/quran_tools_api.dart';
import 'package:rafiq/features/quran_tools/data/quran_tools_store.dart';

class QuranToolsDownloader {
  static bool _running = false;

  /// نص الحالة اللي بيتعرض في شاشة المصادر بس.
  static final ValueNotifier<String> status = ValueNotifier<String>('لسه بيبدأ');

  static const int totalSuras = 114;
  static const Duration _gap = Duration(milliseconds: 350);

  static Future<void> start() async {
    if (_running) return;
    _running = true;
    try {
      await _run();
    } catch (error) {
      debugPrint('QuranToolsDownloader: $error');
    } finally {
      _running = false;
    }
  }

  static Future<void> _run() async {
    var ready = 0;
    var failuresInARow = 0;
    for (var sura = 1; sura <= totalSuras; sura++) {
      final hasIerab =
          await QuranToolsStore.hasSura(QuranToolsStore.ierab, sura);
      final hasTajweed =
          await QuranToolsStore.hasSura(QuranToolsStore.tajweed, sura);
      if (hasIerab && hasTajweed) {
        ready++;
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
      if (failuresInARow >= 6) {
        status.value = 'هيكمل لما النت يرجع';
        return;
      }
    }
    status.value = ready >= totalSuras ? 'جاهز' : 'ناقص $ready من $totalSuras';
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
