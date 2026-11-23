import 'package:flutter/material.dart';
import 'package:rafiq/features/exams/domain/exam_models.dart';

class ExamPreviewScreen extends StatelessWidget {
  const ExamPreviewScreen({super.key, required this.exam});
  final ExamRecord exam;

  String _range(ExamQuestion q) {
    final start = 'سورة ${q.startSurah}، الآية ${q.startAyah}';
    final end = 'سورة ${q.endSurah}، الآية ${q.endAyah}';
    return '$start إلى $end';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('معاينة الاختبار')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(exam.title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
          Text(exam.scopeLabel, textAlign: TextAlign.center),
          const SizedBox(height: 20),
          for (final q in exam.questions)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('السؤال ${q.order}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  const Text('سمّع من قوله تعالى:'),
                  Text('﴿${q.startText}﴾', textDirection: TextDirection.rtl, style: const TextStyle(fontSize: 19, height: 1.8)),
                  const Text('إلى قوله تعالى:'),
                  Text('﴿${q.endText}﴾', textDirection: TextDirection.rtl, style: const TextStyle(fontSize: 19, height: 1.8)),
                  const SizedBox(height: 6),
                  Text(_range(q), textAlign: TextAlign.end, style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
            ),
          const SizedBox(height: 16),
          const Text('هذه معاينة داخل التطبيق. حفظ الاختبار وسجل التكرار وتصدير PDF ستضاف في المرحلة التالية.', textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
