// شاشة التذكيرات: تذكير لكل ورد (بعد الفجر، بعد العصر، قبل النوم، أو لو الورد
// ما خلصش). الرسائل لطيفة، وتقدر توقف أي تذكير أو تمسحه.

import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:rafiq/features/wird/data/wird_notifications.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';

class WirdRemindersScreen extends StatefulWidget {
  const WirdRemindersScreen({super.key});

  @override
  State<WirdRemindersScreen> createState() => _WirdRemindersScreenState();
}

class _WirdRemindersScreenState extends State<WirdRemindersScreen> {
  WirdData? _data;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final d = await WirdStore.load();
    if (mounted) setState(() => _data = d);
  }

  void _toast(String t) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _save() async {
    await WirdStore.save(_data!);
    if (mounted) setState(() {});
  }

  Future<void> _add(WirdPlan plan) async {
    final r = await showDialog<WirdReminder>(
      context: context,
      builder: (_) => const _AddReminderDialog(),
    );
    if (r == null) return;
    final ok = await WirdNotifications.requestPermission();
    plan.reminders.add(r);
    await _save();
    if (!ok && mounted) {
      _toast('الإشعارات مش مسموحة للتطبيق. فعّلها من إعدادات الموبايل عشان التذكير يظهر.');
    }
  }

  String _time(WirdReminder r) {
    final h = r.hour.toString().padLeft(2, '0');
    final m = r.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
 actions: [ const HelpButton(helpKey: 'wird_reminders') ],
title: const Text('التذكيرات'), centerTitle: true),
        body: d == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () async {
                            final ok = await WirdNotifications.requestPermission();
                            if (mounted) _toast(ok ? 'الإشعارات مسموحة.' : 'الإشعارات مش مسموحة.');
                          },
                          icon: const Icon(Icons.notifications_active_outlined),
                          label: const Text('اسمح بالإشعارات'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            try {
                              await WirdNotifications.showNow();
                            } catch (e) {
                              if (mounted) _toast('فشل الإشعار: $e');
                            }
                          },
                          icon: const Icon(Icons.bolt),
                          label: const Text('جرّب إشعار دلوقتي'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            try {
                              await WirdNotifications.scheduleTestInOneMinute();
                              if (mounted) _toast('اتجدول إشعار بعد دقيقة. اقفل الشاشة وانتظر.');
                            } catch (e) {
                              if (mounted) _toast('فشلت الجدولة: $e');
                            }
                          },
                          icon: const Icon(Icons.schedule),
                          label: const Text('جرّب جدولة بعد دقيقة'),
                        ),
                      ],
                    ),
                  ),
                  if (d.plans.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('أنشئ ورد الأول وبعدين ضيف له تذكيرات.', textAlign: TextAlign.center),
                    ),
                  for (final p in d.plans)
                    Card(
                      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                              child: Text(p.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                            ),
                            for (final r in p.reminders)
                              SwitchListTile(
                                title: Text(r.label),
                                subtitle: Text(
                                  r.type == 'ifNotDone'
                                      ? '${_time(r)} • بس لو الورد ما خلصش'
                                      : '${_time(r)} • كل يوم',
                                ),
                                value: r.enabled,
                                secondary: IconButton(
                                  tooltip: 'مسح التذكير',
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () async {
                                    p.reminders.remove(r);
                                    await _save();
                                  },
                                ),
                                onChanged: (v) async {
                                  r.enabled = v;
                                  await _save();
                                },
                              ),
                            TextButton.icon(
                              onPressed: () => _add(p),
                              icon: const Icon(Icons.add_alarm),
                              label: const Text('أضف تذكير'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'التذكير ممكن يتأخر دقايق بسبب توفير البطارية. التطبيق بيجدول 30 يوم قدّام ويعيد الجدولة كل ما تفتحه.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _AddReminderDialog extends StatefulWidget {
  const _AddReminderDialog();

  @override
  State<_AddReminderDialog> createState() => _AddReminderDialogState();
}

class _AddReminderDialogState extends State<_AddReminderDialog> {
  static const _presets = <String, (int, int, String)>{
    'بعد الفجر': (6, 0, 'fixed'),
    'بعد العصر': (17, 0, 'fixed'),
    'قبل النوم': (22, 30, 'fixed'),
    'لو الورد ما خلصش': (21, 0, 'ifNotDone'),
  };

  String _label = 'بعد الفجر';
  TimeOfDay _time = const TimeOfDay(hour: 6, minute: 0);

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('تذكير جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final e in _presets.entries)
                  ChoiceChip(
                    label: Text(e.key),
                    selected: _label == e.key,
                    onSelected: (_) => setState(() {
                      _label = e.key;
                      _time = TimeOfDay(hour: e.value.$1, minute: e.value.$2);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final t = await showTimePicker(context: context, initialTime: _time);
                if (t != null) setState(() => _time = t);
              },
              icon: const Icon(Icons.access_time),
              label: Text('الميعاد: ${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(
              context,
              WirdReminder(
                id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
                label: _label,
                hour: _time.hour,
                minute: _time.minute,
                type: _presets[_label]!.$3,
              ),
            ),
            child: const Text('أضف'),
          ),
        ],
      ),
    );
  }
}
