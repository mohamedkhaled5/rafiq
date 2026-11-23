# رفيق — تحديث تجربة المصحف

- يبدأ التطبيق مباشرة على المصحف، الصفحة الأولى (سورة الفاتحة).
- فهرس السور متاح من أيقونة القائمة داخل شاشة المصحف.
- السحب الأفقي يقلب الصفحة عند وضع العرض الملائم.
- عند التكبير، تبقى إيماءات التكبير والتحريك لمحرك QVP.
- زر الحفظ نشط بعد تحميل الصفحة: يحفظ الصفحة أو الكلمة المحددة.
- زر ملاءمة الصفحة ينفذ reset ثم fit بعد إطار العرض التالي.

## التركيب
من جذر المشروع:

```bash
unzip -o rafiq_reader_experience_patch.zip -d /tmp/rafiq_reader_experience_patch
cp -r /tmp/rafiq_reader_experience_patch/lib/* lib/
dart format lib/app/rafiq_app.dart lib/features/mushaf/presentation/mushaf_reader_screen.dart
flutter analyze
flutter build apk --debug
```

اختبر فتح الفاتحة، السحب يمينًا ويسارًا، الحفظ دون تحديد كلمة، حفظ كلمة محددة، ثم التكبير والضغط على «ملاءمة الصفحة».
