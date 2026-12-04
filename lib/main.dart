import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/app/rafiq_app.dart';
import 'package:rafiq/features/quran_tools/data/quran_tools_downloader.dart';
import 'package:rafiq/features/surah_audio/domain/surah_audio_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SurahAudioService.init();
  runApp(const ProviderScope(child: RafiqApp()));
  // تنزيل هادي في الخلفية، مابيستناهوش حد ومابيظهرش لو فشل.
  Future<void>.delayed(const Duration(seconds: 5), QuranToolsDownloader.start);
}
