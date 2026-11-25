إصلاح أخطاء الصياغة في تحديث مشغل القرآن

استبدل الملفين التاليين بالملفات الموجودة داخل المجلد lib:
- lib/features/audio/presentation/quran_mini_player.dart
- lib/features/mushaf/presentation/mushaf_reader_screen.dart

الإصلاحات:
- تحويل فواصل الأسطر التي أُدرجت كنص حرفي \\n إلى فواصل أسطر حقيقية، وهي سبب أخطاء Expected an identifier / Expected a class member.
- إصلاح قيمة clamp إلى int صراحة.
- استخدام initialValue في DropdownButtonFormField بدل value لتجنب التحذير.
- إزالة دالة غير مستخدمة.

بعد الاستبدال شغّل:
flutter analyze
flutter run

هذا إصلاح للأخطاء الظاهرة في تقرير Dart المرسل، ولم يتم تشغيل Flutter SDK في بيئة إعداد الملف.
