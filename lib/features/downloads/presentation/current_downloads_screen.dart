// صفحة «التحميلات الحالية»: كل اللي بينزل دلوقتي في مكان واحد.
// نفس المحتوى بيظهر كمان كقسم فوق تبويبات شاشة التحميلات، وبسطر صغير
// في الشريط الجانبي فيه العدد.

import 'package:flutter/material.dart';
import 'package:rafiq/core/help/help_button.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/downloads/presentation/download_progress.dart';

/// الصفحة الكاملة اللي بتفتح من الشريط الجانبي أو من الدايرة الصغيرة.
class CurrentDownloadsScreen extends StatelessWidget {
  const CurrentDownloadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('التحميلات الحالية'),
          centerTitle: true,
          actions: const [HelpButton(helpKey: 'current_downloads')],
        ),
        body: const CurrentDownloadsView(),
      ),
    );
  }
}

/// قايمة التحميلات. [embedded] بمعناها إنها جوه شاشة التحميلات: بتعرض
/// أول 3 تحميلات بس وفيه زرار «عرض كل التحميلات»، والباقي في الصفحة الكاملة.
class CurrentDownloadsView extends StatelessWidget {
  const CurrentDownloadsView({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final dm = DownloadManager.instance;
    return AnimatedBuilder(
      animation: dm,
      builder: (context, _) {
        final tasks = dm.tasks;
        if (tasks.isEmpty) {
          return _EmptyState(waitingForWifi: dm.waitingForWifi);
        }
        final rows = _buildRows(dm, tasks);
        final header = ListTile(
          dense: true,
          leading: ProgressRing(value: dm.overallProgress, size: 40),
          title: Text(
            '${tasks.length} تحميل${dm.waitingForWifi ? ' • في انتظار الواي فاي' : ''}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          trailing: TextButton(
            onPressed: dm.cancelAll,
            child: const Text('إيقاف الكل'),
          ),
        );
        if (embedded) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              header,
              ...rows.take(3),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () =>
                      Navigator.of(context).pushNamed('/current-downloads'),
                  icon: const Icon(Icons.list_alt),
                  label: Text(
                    rows.length > 3
                        ? 'عرض كل التحميلات (${tasks.length})'
                        : 'عرض صفحة التحميلات الحالية',
                  ),
                ),
              ),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [header, ...rows],
        );
      },
    );
  }

  /// كل تحميل في سطر، إلا لو بقى فيه 3 سور أو أكتر لنفس القارئ بنفس
  /// النوع: ساعتها بنجمعهم في سطر واحد بنسبة كلية بدل 114 سطر.
  List<Widget> _buildRows(DownloadManager dm, List<DownloadTask> tasks) {
    final rows = <Widget>[];
    final buckets = <String, List<DownloadTask>>{};
    for (final task in tasks) {
      final isAudio = task.group == DownloadGroup.ayahAudio ||
          task.group == DownloadGroup.surahAudio;
      if (!isAudio) {
        rows.add(DownloadTaskTile(
          task: task,
          onCancel: () => dm.cancelTask(task.id),
        ));
        continue;
      }
      final parts = task.id.split(':');
      final reciter = parts.length > 1 ? parts[1] : '';
      (buckets['${task.group.name}:$reciter'] ??= <DownloadTask>[]).add(task);
    }
    buckets.forEach((_, list) {
      if (list.length < 3) {
        for (final task in list) {
          rows.add(DownloadTaskTile(
            task: task,
            onCancel: () => dm.cancelTask(task.id),
          ));
        }
        return;
      }
      final first = list.first;
      final reciterName = (first.subtitle ?? '').split(' • ').first;
      final isAyah = first.group == DownloadGroup.ayahAudio;
      var progressSum = 0.0;
      var progressCount = 0;
      var leftSum = 0;
      var leftKnown = false;
      Duration? longest;
      var anyRunning = false;
      for (final task in list) {
        if (task.isRunning) anyRunning = true;
        final p = task.progress;
        if (p != null) {
          progressSum += p;
          progressCount++;
        }
        final left = task.remainingBytes;
        if (left != null) {
          leftSum += left;
          leftKnown = true;
        }
        final remaining = task.remaining;
        if (remaining != null && (longest == null || remaining > longest)) {
          longest = remaining;
        }
      }
      rows.add(DownloadGroupTile(
        title: isAyah
            ? 'تلاوة آية آية • $reciterName'
            : 'سور كاملة • $reciterName',
        subtitle: '${list.length} سورة في الطابور',
        progress: progressCount == 0 ? null : progressSum / progressCount,
        running: anyRunning,
        bytesLeft: leftKnown ? leftSum : null,
        remaining: longest,
        // لو فيه سورة شغالة دلوقتي مش بنعرض إيقاف، لأن إيقاف السورة
        // الشغالة لوحدها مش مدعوم؛ «إيقاف الكل» فوق هو اللي يوقفها.
        onCancel: anyRunning
            ? null
            : () {
                for (final task in list) {
                  dm.cancelTask(task.id);
                }
              },
      ));
    });
    return rows;
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.waitingForWifi});

  final bool waitingForWifi;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.download_done, size: 34),
          const SizedBox(height: 8),
          const Text(
            'مفيش تحميل شغال دلوقتي',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            waitingForWifi
                ? 'في انتظار الواي فاي...'
                : 'أي تحميل تبدأه هيبان هنا: بينزل إيه، ونسبته، وفاضل قد إيه.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
