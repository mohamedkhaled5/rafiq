import 'package:flutter/material.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

class AyahText extends StatelessWidget {
  const AyahText({super.key, required this.ayah, this.fontSize = 26});
  final QuranAyah ayah;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Text(
    ayah.text,
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.center,
    style: TextStyle(fontSize: fontSize, height: 2.0),
  );
}
