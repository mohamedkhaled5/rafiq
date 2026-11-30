import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/core/providers/core_providers.dart';
import 'package:rafiq/features/exams/data/exam_history_store.dart';
import 'package:rafiq/features/exams/domain/exam_models.dart';
import 'package:rafiq/features/exams/presentation/exam_preview_screen.dart';

class ExamHistoryScreen extends ConsumerStatefulWidget {
  const ExamHistoryScreen({super.key});

  @override
  ConsumerState<ExamHistoryScreen> createState() => _ExamHistoryScreenState();
}

class _ExamHistoryScreenState extends ConsumerState<ExamHistoryScreen> {
  List<ExamRecord>? _exams;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  ExamHistoryStore get _store => ExamHistoryStore(ref.read(databaseProvider));

  Future<void> _load() async {
    try {
      final list = await _store.loadAll();
      if (mounted) setState(() => _exams = list);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _delete(ExamRecord exam) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الاختبار من السجل؟'),
        content: Text(exam.title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    await _store.delete(exam.id);
    await _load();
  }

  String _date(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final exams = _exams;
    return Scaffold(
      appBar: AppBar(title: const Text('سجل الاختبارات'), actions: const [HelpButton(helpKey: 'exam_history')]),
      body: _error != null
          ? Center(child: Text('تعذر تحميل السجل: $_error'))
          : exams == null
              ? const Center(child: CircularProgressIndicator())
              : exams.isEmpty
                  ? const Center(child: Text('لا توجد اختبارات محفوظة بعد.'))
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: exams.length,
                      itemBuilder: (_, i) {
                        final e = exams[i];
                        return Card(
                          child: ListTile(
                            title: Text(e.title),
                            subtitle: Text('${e.scopeLabel} - ${e.questions.length} أسئلة - ${_date(e.createdAt)}'),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => _delete(e),
                            ),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ExamPreviewScreen(exam: e, alreadySaved: true),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
    );
  }
}
