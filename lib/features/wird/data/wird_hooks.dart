// نقطة ربط للتذكيرات (نسخة التذكيرات الحقيقية).

import 'package:rafiq/features/wird/data/wird_notifications.dart';

class WirdHooks {
  /// بيتنده مرة لما التطبيق يفتح.
  static Future<void> init() async {
    await WirdNotifications.init();
    await WirdNotifications.reschedule();
  }

  /// بيتنده بعد أي حفظ للورد.
  static void onChanged() => WirdNotifications.scheduleSoon();
}
