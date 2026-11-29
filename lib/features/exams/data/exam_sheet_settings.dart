import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';

/// What the user chose for the look of exported exam sheets: the teacher name
/// (printed under the title) and a logo (top left of every page). Both are
/// optional. Stored as two small files in the app folder, no database.
class ExamSheet {
  const ExamSheet({this.teacherName = '', this.logo, this.removeDarkBackground = false});

  final String teacherName;

  /// PNG bytes of the logo, or null when the user did not pick one.
  final Uint8List? logo;

  /// Whether the dark background around the logo is made transparent.
  final bool removeDarkBackground;
}

class ExamSheetSettings {
  static Future<File> _file(String name) async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$name');
  }

  /// Reads the saved settings. Never throws: a missing or broken file simply
  /// means "no name, no logo".
  static Future<ExamSheet> load() async {
    try {
      var name = '';
      var remove = false;
      final f = await _file('exam_sheet_settings.json');
      if (await f.exists()) {
        final m = jsonDecode(await f.readAsString());
        if (m is Map) {
          name = (m['teacherName'] ?? '').toString();
          remove = m['removeDarkBackground'] == true;
        }
      }
      Uint8List? logo;
      final lf = await _file('exam_logo.png');
      if (await lf.exists()) logo = await lf.readAsBytes();
      return ExamSheet(teacherName: name.trim(), logo: logo, removeDarkBackground: remove);
    } catch (_) {
      return const ExamSheet();
    }
  }

  static Future<void> saveName(String name) async {
    final current = await load();
    await _writeJson(name.trim(), current.removeDarkBackground);
  }

  static Future<void> _writeJson(String name, bool remove) async {
    final f = await _file('exam_sheet_settings.json');
    await f.writeAsString(jsonEncode({'teacherName': name, 'removeDarkBackground': remove}), flush: true);
  }

  /// Takes the picked image, shrinks it (300 px wide), optionally makes the
  /// dark background transparent, and saves the result. The shrunk original
  /// is kept so the background switch can be changed later.
  static Future<void> saveLogo(Uint8List picked, {required bool removeDarkBackground}) async {
    final original = await _toPng(picked);
    await (await _file('exam_logo_original.png')).writeAsBytes(original, flush: true);
    final logo = removeDarkBackground ? await _removeBackground(original) : original;
    await (await _file('exam_logo.png')).writeAsBytes(logo, flush: true);
    final current = await load();
    await _writeJson(current.teacherName, removeDarkBackground);
  }

  /// Applies the background switch to the already picked logo.
  static Future<void> setRemoveBackground(bool remove) async {
    final of = await _file('exam_logo_original.png');
    if (await of.exists()) {
      final original = await of.readAsBytes();
      final logo = remove ? await _removeBackground(original) : original;
      await (await _file('exam_logo.png')).writeAsBytes(logo, flush: true);
    }
    final current = await load();
    await _writeJson(current.teacherName, remove);
  }

  static Future<void> clearLogo() async {
    for (final n in ['exam_logo.png', 'exam_logo_original.png']) {
      final f = await _file(n);
      if (await f.exists()) await f.delete();
    }
  }

  static Future<Uint8List> _toPng(Uint8List raw) async {
    final codec = await ui.instantiateImageCodec(raw, targetWidth: 300);
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) throw StateError('تعذرت قراءة الصورة.');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  /// Makes the dark pixels that touch the picture border transparent (the
  /// black corners around a round logo). Dark pixels inside the logo stay.
  static Future<Uint8List> _removeBackground(Uint8List png) async {
    final codec = await ui.instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final w = image.width;
    final h = image.height;
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (data == null) throw StateError('تعذرت قراءة الصورة.');
    final px = Uint8List.fromList(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));

    bool dark(int i, int limit) =>
        px[i * 4 + 3] == 0 || (px[i * 4] < limit && px[i * 4 + 1] < limit && px[i * 4 + 2] < limit);

    final bg = Uint8List(w * h);
    final stack = <int>[];
    void seed(int x, int y) {
      final i = y * w + x;
      if (bg[i] == 0 && dark(i, 70)) {
        bg[i] = 1;
        stack.add(i);
      }
    }

    for (var x = 0; x < w; x++) {
      seed(x, 0);
      seed(x, h - 1);
    }
    for (var y = 0; y < h; y++) {
      seed(0, y);
      seed(w - 1, y);
    }
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      final x = i % w;
      final y = i ~/ w;
      if (x > 0) seed(x - 1, y);
      if (x < w - 1) seed(x + 1, y);
      if (y > 0) seed(x, y - 1);
      if (y < h - 1) seed(x, y + 1);
    }
    // One extra pass: darkish pixels touching the removed area (the edge).
    final edge = <int>[];
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        if (bg[i] == 1) continue;
        final touches = bg[i - 1] == 1 || bg[i + 1] == 1 || bg[i - w] == 1 || bg[i + w] == 1;
        if (touches && dark(i, 110)) edge.add(i);
      }
    }
    for (final i in edge) {
      bg[i] = 1;
    }
    for (var i = 0; i < w * h; i++) {
      if (bg[i] == 1) px[i * 4 + 3] = 0;
    }

    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(px, w, h, ui.PixelFormat.rgba8888, done.complete);
    final out = await done.future;
    final bytes = await out.toByteData(format: ui.ImageByteFormat.png);
    out.dispose();
    if (bytes == null) throw StateError('تعذرت معالجة الصورة.');
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  }
}
