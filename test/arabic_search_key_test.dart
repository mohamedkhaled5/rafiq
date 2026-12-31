// مقارنة مفاتيح البحث بحساب المحرك نفسه، كلمة كلمة، على كل صفحات المصحف.
//
// الاختبار الأول بيقارن بالبصمات المحفوظة في
// test/fixtures/arabic_keys_fingerprints.json. البصمات دي طلعت من محرك QVP نفسه
// (نسخة WebAssembly الرسمية من نفس كود Rust اللي في libqvp_ffi.so، لأن مكتبة
// أندرويد مش بتتحمّل على لينكس)، على الصورة اللي البحث بيدوّر بيها (form اسمه
// search) وعلى rasm_uthmani كمان.
//
// الاختبار التاني بيقارن بالمحرك مباشرة لو المكتبة الأصلية موجودة على الجهاز
// (على أندرويد أو لو حطيت libqvp_ffi.so في مكان يلاقيه)، وبيتخطى نفسه لو لأ.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qvp_flutter/qvp_flutter.dart';
import 'package:rafiq/features/search/data/arabic_search_key.dart';

const int _prime = 0x01000193;
const int _offsetA = 0x811c9dc5;
const int _offsetB = 0x01000193;
const int _pageCount = 604;

/// FNV-1a 32 على وحدات UTF-16، نفس الهاش اللي اتعملت بيه البصمات.
int _fingerprint(String s, int offset) {
  var h = offset;
  for (var i = 0; i < s.length; i++) {
    h = ((h ^ s.codeUnitAt(i)) * _prime) & 0xFFFFFFFF;
  }
  return h;
}

String _pageAsset(int page) =>
    'assets/mushaf/pages/${page.toString().padLeft(3, '0')}.words.json';

Map<String, dynamic> _readPage(int page) =>
    jsonDecode(File(_pageAsset(page)).readAsStringSync()) as Map<String, dynamic>;

String _searchForm(Map<String, dynamic> forms) {
  final raw = (forms['rasm_uthmani'] ?? '').toString();
  return (forms['search'] ?? raw).toString();
}

void main() {
  test('مفاتيح البحث زي المحرك في كل كلمة في 604 صفحة (بصمات)', () {
    final fixture =
        jsonDecode(File('test/fixtures/arabic_keys_fingerprints.json').readAsStringSync())
            as Map<String, dynamic>;
    final pages = fixture['pages'] as Map<String, dynamic>;

    var words = 0;
    final mismatched = <String>[];
    for (var page = 1; page <= _pageCount; page++) {
      final json = _readPage(page);
      final searchLines = StringBuffer();
      final rasmLines = StringBuffer();
      for (final entry in json.entries) {
        final forms = entry.value as Map;
        final search = _searchForm(Map<String, dynamic>.from(forms));
        final rasm = (forms['rasm_uthmani'] ?? '').toString();
        searchLines.write('$search\t${ArabicSearchKey.normalize(search)}\t${ArabicSearchKey.looseKey(search)}\n');
        rasmLines.write('$rasm\t${ArabicSearchKey.normalize(rasm)}\t${ArabicSearchKey.looseKey(rasm)}\n');
        words++;
      }
      final expected = pages['$page'] as Map<String, dynamic>;
      final expectedSearch = expected['search'] as List;
      final expectedRasm = expected['rasm'] as List;
      if (expected['words'] != json.length) {
        mismatched.add('صفحة $page: عدد الكلمات ${json.length} مش ${expected['words']}');
      }
      for (final (name, buffer, want) in [
        ('صورة البحث', searchLines.toString(), expectedSearch),
        ('rasm_uthmani', rasmLines.toString(), expectedRasm),
      ]) {
        final a = _fingerprint(buffer, _offsetA);
        final b = _fingerprint(buffer, _offsetB);
        if (a != want[0] || b != want[1]) {
          mismatched.add('صفحة $page ($name): $a/$b مش ${want[0]}/${want[1]}');
        }
      }
    }

    // ignore: avoid_print
    print('اتقارنت $words كلمة في $_pageCount صفحة، والمفاتيح: normalize و looseKey على صورتين لكل كلمة.');
    expect(mismatched, isEmpty, reason: mismatched.take(10).join('\n'));
    expect(words, fixture['totalWords']);
  });

  test('مفاتيح البحث زي المحرك مباشرة (لو مكتبة المحرك موجودة)', () {
    QvpEngine engine;
    try {
      engine = QvpEngine.open();
    } catch (error) {
      markTestSkipped('مكتبة المحرك مش موجودة على الجهاز، اتقارن بالبصمات بدالها: $error');
      return;
    }
    try {
      var compared = 0;
      final mismatched = <String>[];
      for (var page = 1; page <= _pageCount; page++) {
        for (final entry in _readPage(page).entries) {
          final forms = Map<String, dynamic>.from(entry.value as Map);
          final search = _searchForm(forms);
          final rasm = (forms['rasm_uthmani'] ?? '').toString();
          for (final word in [search, rasm]) {
            compared += 2;
            if (ArabicSearchKey.normalize(word) != engine.normalize(word)) {
              mismatched.add('${entry.key}: normalize("$word")');
            }
            if (ArabicSearchKey.looseKey(word) != engine.looseKey(word)) {
              mismatched.add('${entry.key}: looseKey("$word")');
            }
          }
        }
      }
      // ignore: avoid_print
      print('اتقارن $compared مفتاح مع المحرك مباشرة، والفروق: ${mismatched.length}.');
      expect(mismatched, isEmpty, reason: mismatched.take(10).join('\n'));
    } finally {
      engine.dispose();
    }
  });
}
