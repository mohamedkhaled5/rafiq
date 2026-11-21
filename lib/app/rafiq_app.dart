import 'package:flutter/material.dart';
import 'package:rafiq/features/quran/presentation/surahs_screen.dart';

class RafiqApp extends StatelessWidget {
  const RafiqApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'رفيق',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, colorSchemeSeed: const Color(0xFF28745B)),
    home: const SurahsScreen(),
  );
}
