import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:rafiq/features/downloads/presentation/current_downloads_screen.dart';
import 'package:rafiq/features/downloads/presentation/downloads_screen.dart';
import 'package:rafiq/features/exams/presentation/exams_home_screen.dart';
import 'package:rafiq/features/mushaf/presentation/mushaf_reader_screen.dart';
import 'package:rafiq/features/index/presentation/index_screen.dart';
import 'package:rafiq/features/quran/presentation/surahs_screen.dart';
import 'package:rafiq/features/surah_audio/presentation/surah_player_screen.dart';

class RafiqApp extends StatelessWidget {
  const RafiqApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'رفيق',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: ThemeData(
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFF28745B),
    ),
    home: const MushafReaderScreen(initialPage: 1, resumeLast: true),
    routes: {
      '/surahs': (_) => const SurahsScreen(),
      '/index': (_) => const IndexScreen(),
      '/exams': (_) => const ExamsHomeScreen(),
      '/downloads': (_) => const DownloadsScreen(),
      '/current-downloads': (_) => const CurrentDownloadsScreen(),
      '/surah-player': (_) => const SurahPlayerScreen(),
    },
  );
}

