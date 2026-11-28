// تذكيرات الورد بإشعارات محلية على الموبايل (من غير إنترنت).
//
// طريقة الشغل: بنجدول إشعارات لـ 30 يوم قدّام، وبنعيد الجدولة كل ما التطبيق
// يتفتح وكل ما الورد يتغيّر (تسجيل صفحات، تعديل تذكير...). عشان كده تذكير
// "لو الورد ما خلصش" بيتلغي لليوم لو خلصت وردك، وبيتحسب الباقي صح.
// لو ما فتحتش التطبيق 30 يوم، التذكيرات بتقف لحد ما تفتحه.
//
// الجدولة inexact: الإشعار ممكن يتأخر دقايق بسبب توفير البطارية، لكن مش محتاج
// صلاحية المنبّهات الدقيقة.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:rafiq/features/wird/data/wird_store.dart';

class WirdNotifications {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static Timer? _debounce;
  static const _daysAhead = 30;
  static const _payloadPrefix = 'wird:';

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'wird_reminders',
      'تذكيرات الورد',
      channelDescription: 'تذكيرات لطيفة بموعد الورد اليومي',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  static Future<void> init() async {
    if (_ready) return;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      _ready = true;
    } catch (e) {
      debugPrint('WirdNotifications.init failed: $e');
    }
  }

  /// بيطلب إذن الإشعارات (أندرويد 13 فما فوق). بيرجّع true لو مسموح.
  static Future<bool> requestPermission() async {
    await init();
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final granted = await android?.requestNotificationsPermission();
      return granted ?? true;
    } catch (e) {
      debugPrint('WirdNotifications.requestPermission failed: $e');
      return false;
    }
  }

  /// إشعار فوري للتجربة.
  static Future<void> showNow() async {
    await init();
    await _plugin.show(
      id: 1,
      title: 'رفيق',
      body: 'تجربة: الإشعارات شغالة.',
      notificationDetails: _details,
    );
  }

  /// إشعار تجريبي بعد دقيقة (يثبت إن الجدولة نفسها شغالة).
  static Future<void> scheduleTestInOneMinute() async {
    await init();
    final at = DateTime.now().add(const Duration(minutes: 1));
    await _plugin.zonedSchedule(
      id: 2,
      title: 'رفيق',
      body: 'تجربة الجدولة: الإشعار ده اتجدول من دقيقة.',
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  static void scheduleSoon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () {
      reschedule();
    });
  }

  static int _idFor(int reminderId, int day) => (reminderId % 1000000) * 50 + day;

  static Future<void> reschedule() async {
    await init();
    if (!_ready) return;
    try {
      final pending = await _plugin.pendingNotificationRequests();
      for (final r in pending) {
        if ((r.payload ?? '').startsWith(_payloadPrefix)) {
          await _plugin.cancel(id: r.id);
        }
      }
      final data = await WirdStore.load();
      final now = DateTime.now();
      final base = WirdStore.today();
      for (final plan in data.plans) {
        for (final rem in plan.reminders) {
          if (!rem.enabled) continue;
          for (var d = 0; d < _daysAhead; d++) {
            final day = base.add(Duration(days: d));
            final at = DateTime(day.year, day.month, day.day, rem.hour, rem.minute);
            if (!at.isAfter(now.add(const Duration(seconds: 30)))) continue;
            if (d == 0 && WirdStore.todayComplete(plan)) continue;
            final left = d == 0 ? WirdStore.todayLeft(plan) : WirdStore.todayTarget(plan);
            final String body;
            if (rem.type == 'ifNotDone' || (d == 0 && left > 0)) {
              body = 'بقي لك $left ${plan.unitWord} لإتمام وردك اليوم';
            } else {
              body = 'حان موعد وردك: ${plan.name}';
            }
            await _plugin.zonedSchedule(
              id: _idFor(rem.id, d),
              title: plan.name,
              body: body,
              scheduledDate: tz.TZDateTime.from(at, tz.UTC),
              notificationDetails: _details,
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              payload: '$_payloadPrefix${plan.id}',
            );
          }
        }
      }
    } catch (e) {
      debugPrint('WirdNotifications.reschedule failed: $e');
    }
  }
}
