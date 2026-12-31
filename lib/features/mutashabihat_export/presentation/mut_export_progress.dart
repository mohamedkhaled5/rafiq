import 'dart:async';

import 'package:flutter/material.dart';
import 'package:rafiq/features/mutashabihat_export/data/mut_export_options.dart';

/// What the progress dialog shows right now.
class ExportStep {
  const ExportStep(this.label, this.value);
  final String label;

  /// 0..1 for a known amount of work, null while it is open-ended.
  final double? value;
}

/// Drives the "it is working" dialog: update the line as the export moves on,
/// then close it.
class ExportProgress {
  ExportProgress();

  final ValueNotifier<ExportStep> step = ValueNotifier<ExportStep>(const ExportStep('بجهّز الملف…', null));
  BuildContext? _dialogContext;

  void update(String label, [double? value]) {
    if (step.value.label == label && step.value.value == value) return;
    step.value = ExportStep(label, value);
  }

  void close() {
    final ctx = _dialogContext;
    _dialogContext = null;
    if (ctx != null && ctx.mounted) Navigator.of(ctx).pop();
  }
}

/// Opens the progress dialog and returns the handle that updates it. The
/// caller closes it, also when the export throws.
ExportProgress showExportProgress(BuildContext context) {
  final progress = ExportProgress();
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      progress._dialogContext = ctx;
      return PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('بيتصدّر…', textDirection: TextDirection.rtl),
          content: ValueListenableBuilder<ExportStep>(
            valueListenable: progress.step,
            builder: (ctx, step, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(step.label, textDirection: TextDirection.rtl),
                const SizedBox(height: 14),
                LinearProgressIndicator(value: step.value),
                const SizedBox(height: 12),
                Text(
                  'سيب التطبيق مفتوح لحد ما يخلص، وبعدها هتطلع شاشة المشاركة.',
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  ));
  return progress;
}

/// Says how long an export can take before it starts. The line about the
/// printed mushaf pages only appears when that style is chosen.
Future<bool> confirmMutExport(BuildContext context, MutExportOptions options) async {
  final mushaf = options.ayahStyle == MutAyahStyle.mushafPage;
  final both = options.format == MutExportFormat.both;
  final answer = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('قبل ما نبدأ التصدير', textDirection: TextDirection.rtl),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'التصدير ممكن ياخد من دقيقة لبعض الدقايق، على حسب عدد النتائج وحجم الملف. خلي التطبيق مفتوح لحد ما تطلع شاشة المشاركة.',
            textDirection: TextDirection.rtl,
          ),
          if (both) ...[
            const SizedBox(height: 8),
            const Text(
              'واخترت PDF وWord مع بعض، فالوقت بيبقى أطول شوية.',
              textDirection: TextDirection.rtl,
              style: TextStyle(fontSize: 13),
            ),
          ],
          if (mushaf) ...[
            const SizedBox(height: 8),
            const Text(
              'واخترت «شكل صفحة المصحف»، وده بيرسم كل آية لوحدها، فهو أطول وأتقل.',
              textDirection: TextDirection.rtl,
              style: TextStyle(fontSize: 13),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('ابدأ التصدير'),
        ),
      ],
    ),
  );
  return answer == true;
}
