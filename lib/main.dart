import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/app/rafiq_app.dart';
import 'package:rafiq/features/surah_audio/domain/surah_audio_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SurahAudioService.init();
  runApp(const ProviderScope(child: RafiqApp()));
}
