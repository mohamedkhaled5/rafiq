// شكل واحد لكل تحميل في التطبيق: دايرة عليها النسبة، وسطر بيقول
// بينزل إيه وفاضل قد إيه. أي شاشة عندها تحميل بتستخدم الحاجتين دول
// علشان الشكل يبقى واحد في كل مكان.

import 'package:flutter/material.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';

/// الحجم بصيغة مقروءة: 12.4 ميجا.
String formatMb(num bytes) => '${(bytes / 1000000).toStringAsFixed(1)} ميجا';

/// الوقت الباقي بكلام مفهوم: دقيقة، دقيقتين، 5 دقايق، 1:20 ساعة.
String formatRemaining(Duration d) {
  final seconds = d.inSeconds;
  if (seconds < 45) return 'أقل من دقيقة';
  final minutes = (seconds / 60).round();
  if (minutes < 60) {
    if (minutes == 1) return 'دقيقة';
    if (minutes == 2) return 'دقيقتين';
    return '$minutes دقايق';
  }
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (rest == 0) {
    if (hours == 1) return 'ساعة';
    if (hours == 2) return 'ساعتين';
    return '$hours ساعات';
  }
  return '$hours:${rest.toString().padLeft(2, '0')} ساعة';
}

/// دايرة التحميل: القوس بيتحرك مع النسبة، وفي النص النسبة المئوية.
/// لو النسبة لسه مش معروفة بتلف وبيبان في نصها "…" بدل ما تقول 0% وهي
/// مش صفر، وده الفرق بين "مش عارفين" و"لسه ما نزلش حاجة".
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    this.size = 40,
    this.strokeWidth = 3.5,
    this.showLabel = true,
  });

  final double? value;
  final double size;
  final double strokeWidth;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: value,
              strokeWidth: strokeWidth,
              backgroundColor: color.withValues(alpha: 0.15),
            ),
          ),
          if (showLabel)
            Text(
              value == null ? '…' : '${(value! * 100).round()}%',
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: size * 0.27,
                fontWeight: FontWeight.bold,
                color: color,
                height: 1,
              ),
            ),
        ],
      ),
    );
  }
}

/// سطر تحميل واحد: الاسم، بينزل إيه، فاضل قد إيه، وزرار إيقاف لو ينفع.
class DownloadTaskTile extends StatelessWidget {
  const DownloadTaskTile({super.key, required this.task, this.onCancel});

  final DownloadTask task;
  final VoidCallback? onCancel;

  /// السطر اللي تحت الاسم: «التلاوة • فاضل 12.4 ميجا • حوالي دقيقتين».
  static String statusLine(DownloadTask task) {
    final parts = <String>[];
    final subtitle = task.subtitle;
    if (subtitle != null && subtitle.trim().isNotEmpty) parts.add(subtitle);
    if (task.isRunning) {
      final left = task.remainingBytes;
      if (left != null) parts.add('فاضل ${formatMb(left)}');
      final remaining = task.remaining;
      if (remaining != null) parts.add('حوالي ${formatRemaining(remaining)}');
    } else {
      parts.add('في الانتظار');
    }
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: task.isRunning
          ? ProgressRing(value: task.progress, size: 42)
          : const SizedBox(
              width: 42,
              height: 42,
              child: Icon(Icons.schedule),
            ),
      title: Text(task.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        statusLine(task),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: onCancel == null || !task.canCancel
          ? null
          : IconButton(
              tooltip: 'إيقاف',
              icon: const Icon(Icons.close),
              onPressed: onCancel,
            ),
    );
  }
}

/// سطر مجمّع لما يبقى فيه تحميلات كتير من نفس النوع (زي «القرآن كامل»
/// اللي بيدخل 114 سورة في الطابور): بيعرضهم كسطر واحد بنسبة كلية.
class DownloadGroupTile extends StatelessWidget {
  const DownloadGroupTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.progress,
    required this.running,
    this.bytesLeft,
    this.remaining,
    this.onCancel,
  });

  final String title;
  final String subtitle;
  final double? progress;
  final bool running;
  final int? bytesLeft;
  final Duration? remaining;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final parts = <String>[subtitle];
    if (bytesLeft != null) parts.add('فاضل ${formatMb(bytesLeft!)}');
    if (remaining != null) parts.add('حوالي ${formatRemaining(remaining!)}');
    return ListTile(
      leading: running
          ? ProgressRing(value: progress, size: 42)
          : const SizedBox(
              width: 42,
              height: 42,
              child: Icon(Icons.schedule),
            ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(parts.join(' • '), maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: onCancel == null
          ? null
          : IconButton(
              tooltip: 'إيقاف',
              icon: const Icon(Icons.close),
              onPressed: onCancel,
            ),
    );
  }
}
