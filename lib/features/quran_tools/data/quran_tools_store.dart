// تخزين الإعراب والتجويد والقراءات كملفات صغيرة جوه مجلد التطبيق.
// كل سورة ملف لوحدها، فالتنزيل بيكمل من حيث وقف لو التطبيق اتقفل في النص،
// ومفيش أي تغيير في قاعدة البيانات.

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class QuranToolsStore {
  static const String ierab = 'ierab';
  static const String tajweed = 'tajweed';
  static const String qiraat = 'qiraat';

  static Directory? _root;

  static Future<Directory> _dir() async {
    final cached = _root;
    if (cached != null) return cached;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/quran_tools');
    if (!await dir.exists()) await dir.create(recursive: true);
    _root = dir;
    return dir;
  }

  static Future<File> _file(String kind, int sura) async {
    final dir = await _dir();
    final sub = Directory('${dir.path}/$kind');
    if (!await sub.exists()) await sub.create(recursive: true);
    return File('${sub.path}/${sura.toString().padLeft(3, '0')}.json');
  }

  /// هل السورة دي اتنزلت خلاص؟
  static Future<bool> hasSura(String kind, int sura) async {
    try {
      return await (await _file(kind, sura)).exists();
    } catch (_) {
      return false;
    }
  }

  /// محتوى سورة كاملة: رقم الآية -> النص. بيرجع null لو لسه ماتنزلتش.
  static Future<Map<int, String>?> readSura(String kind, int sura) async {
    try {
      final file = await _file(kind, sura);
      if (!await file.exists()) return null;
      final data = jsonDecode(await file.readAsString());
      if (data is! Map) return null;
      final out = <int, String>{};
      data.forEach((key, value) {
        final number = int.tryParse('$key');
        if (number != null && value is String) out[number] = value;
      });
      return out;
    } catch (_) {
      return null;
    }
  }

  /// كتابة آمنة: ملف مؤقت وبعده إعادة تسمية، فمفيش ملف ناقص لو التطبيق اتقفل.
  static Future<void> writeSura(
    String kind,
    int sura,
    Map<int, String> ayahs,
  ) async {
    if (ayahs.isEmpty) return;
    try {
      final file = await _file(kind, sura);
      final tmp = File('${file.path}.part');
      final payload = <String, String>{
        for (final entry in ayahs.entries) '${entry.key}': entry.value,
      };
      await tmp.writeAsString(jsonEncode(payload), flush: true);
      if (await file.exists()) await file.delete();
      await tmp.rename(file.path);
    } catch (_) {
      // مفيش رسالة للمستخدم: البيانات هتنزل تاني في المرة الجاية.
    }
  }

  /// قراءات آية من الكاش: رقم الكلمة -> النص. بيرجع null لو مش موجودة.
  static Future<Map<int, String>?> readQiraatAyah(int sura, int ayah) async {
    try {
      final file = await _file(qiraat, sura);
      if (!await file.exists()) return null;
      final data = jsonDecode(await file.readAsString());
      if (data is! Map) return null;
      final words = data['$ayah'];
      if (words is! Map) return null;
      final out = <int, String>{};
      words.forEach((key, value) {
        final number = int.tryParse('$key');
        if (number != null && value is String) out[number] = value;
      });
      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }

  /// بيضيف قراءات آية واحدة لملف السورة، من غير ما يمسح اللي قبله.
  static Future<void> writeQiraatAyah(
    int sura,
    int ayah,
    Map<int, String> words,
  ) async {
    if (words.isEmpty) return;
    try {
      final file = await _file(qiraat, sura);
      final all = <String, dynamic>{};
      if (await file.exists()) {
        final old = jsonDecode(await file.readAsString());
        if (old is Map) all.addAll(Map<String, dynamic>.from(old));
      }
      all['$ayah'] = <String, String>{
        for (final entry in words.entries) '${entry.key}': entry.value,
      };
      final tmp = File('${file.path}.part');
      await tmp.writeAsString(jsonEncode(all), flush: true);
      if (await file.exists()) await file.delete();
      await tmp.rename(file.path);
    } catch (_) {}
  }

  /// مسح كل اللي اتنزل (من شاشة المصادر لو احتاج).
  static Future<void> clearAll() async {
    try {
      final dir = await _dir();
      if (await dir.exists()) await dir.delete(recursive: true);
      _root = null;
    } catch (_) {}
  }
}
