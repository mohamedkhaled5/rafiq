import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/core/theme/rafiq_theme.dart';
import 'package:rafiq/core/theme/theme_settings.dart';
import 'package:rafiq/features/downloads/presentation/current_downloads_screen.dart';
import 'package:rafiq/features/downloads/presentation/downloads_screen.dart';
import 'package:rafiq/features/exams/presentation/exams_home_screen.dart';
import 'package:rafiq/features/mushaf/presentation/mushaf_reader_screen.dart';
import 'package:rafiq/features/index/presentation/index_screen.dart';
import 'package:rafiq/features/quran/presentation/surahs_screen.dart';
import 'package:rafiq/features/settings/presentation/appearance_screen.dart';
import 'package:rafiq/features/surah_audio/presentation/surah_player_screen.dart';

class RafiqApp extends ConsumerWidget {
  const RafiqApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // الاختيارات بتتحفظ في ملف الإعدادات، وبتتقرأ قبل ما التطبيق يفتح.
    final settings = ref.watch(themeSettingsProvider);

    return MaterialApp(
      title: 'رفيق',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // التلات أنظمة بتبني ThemeData كاملة، نهاري وليلي، وكل سطح بياخد لونه
      // من الـ ColorScheme.
      theme: rafiqThemeData(
        palette: settings.palette,
        brightness: Brightness.light,
        treatment: settings.treatment,
      ),
      darkTheme: rafiqThemeData(
        palette: settings.palette,
        brightness: Brightness.dark,
        treatment: settings.treatment,
      ),
      themeMode: settings.mode,
      home: const MushafReaderScreen(initialPage: 1, resumeLast: true),
      routes: {
        '/surahs': (_) => const SurahsScreen(),
        '/index': (_) => const IndexScreen(),
        '/exams': (_) => const ExamsHomeScreen(),
        '/downloads': (_) => const DownloadsScreen(),
        '/current-downloads': (_) => const CurrentDownloadsScreen(),
        '/surah-player': (_) => const SurahPlayerScreen(),
        '/appearance': (_) => const AppearanceScreen(),
      },
    );
  }
}
