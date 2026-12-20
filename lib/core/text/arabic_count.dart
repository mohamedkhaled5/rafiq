/// صيغ العدد العربية في العبارات القصيرة.
///
/// القاعدة: الواحد والاثنان لهما صيغتهما، ومن ٣ إلى ١٠ الجمع، ومن ١١ فأكثر
/// يرجع للمفرد المنصوب («تكررت ١١ مرة»)، وليس «١١ مرات».
library;

String _plain(int n) => '$n';

/// «مرة واحدة» / «مرتين» / «٥ مرات» / «١١ مرة».
/// [format] بيحدد شكل الأرقام (عربي أو هندي)، والافتراضي أرقام عادية.
String timesPhrase(int n, {String Function(int)? format}) {
  final f = format ?? _plain;
  if (n == 1) return 'مرة واحدة';
  if (n == 2) return 'مرتين';
  if (n >= 3 && n <= 10) return '${f(n)} مرات';
  return '${f(n)} مرة';
}

/// «كلمة واحدة» / «كلمتين» / «٥ كلمات» / «١١ كلمة».
String wordsPhrase(int n, {String Function(int)? format}) {
  final f = format ?? _plain;
  if (n == 1) return 'كلمة واحدة';
  if (n == 2) return 'كلمتين';
  if (n >= 3 && n <= 10) return '${f(n)} كلمات';
  return '${f(n)} كلمة';
}
