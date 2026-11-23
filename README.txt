تحديث أسماء العلامات المرجعية في رفيق

1) انسخ الملف:
   lib/features/mushaf/presentation/mushaf_reader_screen.dart
   إلى نفس المسار داخل مشروعك واستبدله.

2) افتح lib/core/database/app_database.dart
   وأضف محتوى الملف:
   database_patch/ADD_TO_app_database.dart.txt
   داخل class AppDatabase.

3) تأكد أن دوال الحفظ الحالية تستخدم القيم المباشرة في customStatement:
   [id, page, surah, ayah, word, wordText, title, DateTime.now().toIso8601String()]

4) نفّذ:
   dart format lib/core/database/app_database.dart lib/features/mushaf/presentation/mushaf_reader_screen.dart
   flutter analyze
   flutter run

التعديل لا يغيّر schemaVersion ولا يحتاج build_runner؛ فهو يضيف تحديثًا لاسم العلامة فقط.
