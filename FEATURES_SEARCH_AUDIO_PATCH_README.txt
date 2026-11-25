تحديث البحث ومشغل القرآن – رفيق
================================

محتويات التحديث:
- lib/features/search/data/mushaf_search_index.dart
- lib/features/search/presentation/mushaf_search_screen.dart
- lib/features/audio/presentation/quran_mini_player.dart
- lib/features/mushaf/presentation/mushaf_reader_screen.dart (نسخة معدلة)

طريقة التركيب:
1) خذ نسخة احتياطية من المشروع.
2) فك الضغط من جذر مشروع Flutter مع الحفاظ على المسارات.
3) استبدل mushaf_reader_screen.dart بالنسخة الموجودة في التحديث.
4) تأكد أن مجلد packages/qvp_flutter موجود في المسار نفسه الذي يشير إليه pubspec.yaml.
5) نفّذ:
   flutter pub get
   dart format lib/features/search lib/features/audio/presentation lib/features/mushaf/presentation/mushaf_reader_screen.dart
   flutter analyze
   flutter run

البحث:
- يبني فهرسًا محليًا من ملفات 604 صفحة .words.json عند أول بحث.
- يستخدم QvpEngine.normalize للتطبيع، ثم QvpEngine.looseKey عند عدم وجود أي نتائج مطابقة صارمة؛ وهذا يحاكي سلوك البحث المرن الموثق في QVP.
- يعرض الآية كاملة، السورة، رقم الآية والصفحة، ويظلل الكلمة المطابقة.
- لا ينفذ بحث الجذر الصرفي. البحث المرن في QVP ليس محلل جذور.

الصوت:
- يشغل الآيات بالتتابع من روابط QuranAudioUrlBuilder الموجودة في المشروع.
- القارئ، تشغيل/إيقاف، السابق/التالي، السرعة، وتكرار نطاق من سورة:آية إلى سورة:آية بعدد مرات محدد.
- يغير صفحة المصحف عند تغير الآية اعتمادًا على QvpAtlas.pageOf.
- لا يوجد تظليل متزامن للكلمة؛ لا توجد توقيتات كلمات في ملفات QVP الحالية. بنية الصوت منفصلة ويمكن إضافة مزود توقيت لاحقًا.
- المشغل داخل شاشة المصحف ويعمل أثناء بقاء التطبيق مفتوحًا؛ لم تتم إضافة إشعار تشغيل خلفي/تحكم من شاشة القفل في هذا التحديث.

ملاحظات:
- يلزم اتصال بالإنترنت لتشغيل ملفات الصوت.
- ملفات التوقيت غير مضافة، لذلك لا يتم الادعاء بتزامن الكلمات.
- لم يتم تشغيل flutter analyze أو بناء APK في بيئة إعداد هذا التحديث لعدم توفر Flutter SDK هنا. يرجى إرسال أول مخرجات flutter analyze إن ظهرت أخطاء لأصلحها على نفس النسخة.
