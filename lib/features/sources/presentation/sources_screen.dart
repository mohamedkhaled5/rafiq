// شاشة المصادر: كل المصادر اللي التطبيق بيستخدمها، أسماء بس من غير روابط.
// لما نضيف مصدر جديد في التطبيق، بنضيفه هنا في القايمة _sections تحت.

import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:rafiq/features/audio/domain/quran_reciters.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/downloads/presentation/download_progress.dart';
import 'package:rafiq/features/quran_tools/data/quran_tools_downloader.dart';
import 'package:rafiq/features/surah_audio/data/surah_reciters.dart';

class _Section {
  const _Section(this.title, this.lines);
  final String title;
  final List<String> lines;
}

class SourcesScreen extends StatelessWidget {
  const SourcesScreen({super.key});

  static const List<_Section> _sections = [
    _Section('نص القرآن والفهرس', [
      'نص المصحف الشريف (الرسم العثماني): AlQuran Cloud (نسخة quran-uthmani)',
      'مواضع الأجزاء والأحزاب والمنازل والركوع: AlQuran Cloud',
    ]),
    _Section('صفحات المصحف', [
      'صفحات المصحف وكلماته: حزمة المصحف المدمجة في التطبيق (qvp_flutter)',
    ]),
    _Section('الإعراب والتجويد والقراءات', [
      'المحتوى من مركز تفسير للدراسات القرآنية - مصحف سورة (Public API)',
      'الإعراب: إعداد الفريق العلمي بمركز تفسير',
      'التجويد: أحكام التجويد في كلمات العزيز الحميد - أحمد الطويل',
      'القراءات: بيان القراءات على مستوى الكلمة',
    ]),
    _Section('معاني الكلمات (غريب القرآن)', [
      'الموسوعة القرآنية (Quranpedia) - إصدار 2026-11-21',
      'السراج في بيان غريب القرآن: محمد بن عبد العزيز الخضيري',
      'التبيان في تفسير غريب القرآن: ابن الهائم',
      'تذكرة الأريب في تفسير الغريب: ابن الجوزي',
      'كلمات القرآن: حسنين محمد مخلوف',
    ]),
  ];

  Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.bold,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );

  Widget _line(String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Text(text, style: const TextStyle(fontSize: 16, height: 1.5)),
  );

  @override
  Widget build(BuildContext context) {
    final tafsirs = [for (final t in DownloadManager.tafsirs) t.name];
    final ayahReciters = quranReciters.keys.toList();
    final surahReciterNames = [for (final r in surahReciters) r[0] as String];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
 actions: [ const HelpButton(helpKey: 'sources') ],
title: const Text('المصادر'), centerTitle: true),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            _title(context, 'الإعراب والتجويد'),
            AnimatedBuilder(
              animation: DownloadManager.instance,
              builder: (context, _) {
                final dm = DownloadManager.instance;
                final task = dm.taskOf(QuranToolsDownloader.taskId);
                final error = dm.errors[QuranToolsDownloader.taskId];
                if (task != null) {
                  return ListTile(
                    dense: true,
                    leading: ProgressRing(value: task.progress, size: 36),
                    title: const Text('بينزل في الخلفية'),
                    subtitle: Text(task.subtitle ?? ''),
                  );
                }
                if (error != null) {
                  return ListTile(
                    dense: true,
                    leading: const Icon(Icons.cloud_off),
                    title: const Text('ناقص'),
                    subtitle: Text(error),
                  );
                }
                final status = QuranToolsDownloader.status.value;
                final ready = status == 'جاهز';
                return ListTile(
                  dense: true,
                  leading: Icon(
                    ready ? Icons.check_circle : Icons.info_outline,
                    color: ready
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  title: Text(ready ? 'جاهز على الجهاز' : 'حالة الإعراب والتجويد'),
                  subtitle: Text(status),
                );
              },
            ),
            const Divider(height: 1),
            for (final s in _sections) ...[
              _title(context, s.title),
              for (final l in s.lines) _line(l),
            ],
            _title(context, 'التفاسير'),
            _line('مصدر النصوص: AlQuran Cloud'),
            for (final t in tafsirs) _line(t),
            _title(context, 'التلاوات'),
            _line('ملفات الصوت: Islamic Network (CDN)'),
            ExpansionTile(
              title: Text('قرّاء تلاوة الآيات (${ayahReciters.length})'),
              children: [for (final r in ayahReciters) _line(r)],
            ),
            ExpansionTile(
              title: Text('قرّاء تلاوة السور كاملة (${surahReciterNames.length})'),
              children: [for (final r in surahReciterNames) _line(r)],
            ),
            _title(context, 'الترجمة'),
            _line('لسه مفيش مصدر ترجمة مستخدم في التطبيق.'),
          ],
        ),
      ),
    );
  }
}

