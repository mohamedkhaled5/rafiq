import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/features/exams/presentation/exam_history_screen.dart';
import 'package:rafiq/features/exams/presentation/exam_setup_screen.dart';
import 'package:rafiq/features/exams/presentation/exam_sheet_settings_screen.dart';

class ExamsHomeScreen extends ConsumerWidget {
  const ExamsHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('اختبارات القرآن'), actions: const [HelpButton(helpKey: 'exams_home')]),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.shuffle, size: 32),
              title: const Text('إنشاء اختبار عشوائي منتظم'),
              subtitle: const Text('توزيع الأسئلة على كامل النطاق المختار'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => const ExamSetupScreen(manual: false),
              )),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.edit_note, size: 32),
              title: const Text('إنشاء اختبار يدوي'),
              subtitle: const Text('حدد السورة وآية البداية والنهاية لكل سؤال'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => const ExamSetupScreen(manual: true),
              )),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.history, size: 32),
              title: const Text('سجل الاختبارات'),
              subtitle: const Text('الاختبارات المحفوظة سابقًا'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => const ExamHistoryScreen(),
              )),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.palette_outlined, size: 32),
              title: const Text('شكل ورقة الاختبار'),
              subtitle: const Text('اسم المعلم واللوجو اللي بيظهروا في التصدير'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => const ExamSheetSettingsScreen(),
              )),
            ),
          ),
        ],
      ),
    );
  }
}
