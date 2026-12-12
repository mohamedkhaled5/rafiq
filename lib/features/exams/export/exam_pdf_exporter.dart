import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:rafiq/features/exams/data/exam_sheet_settings.dart';
import 'package:rafiq/features/exams/export/exam_export_content.dart';
import 'package:rafiq/features/exams/export/exam_sheet_style.dart';
import 'package:rafiq/features/exams/export/mushaf_band_renderer.dart';

/// Builds an A4 PDF. Every page is drawn with Flutter's own text engine (the
/// same one that shows the exam on screen) and placed in the PDF as an image,
/// so Arabic letter joining and the Quran marks look exactly as in the app.
/// The text in the PDF is therefore not selectable.
class ExamPdfExporter {
  static const double _pageW = 595;
  static const double _pageH = 842;
  static const double _margin = 48;
  static const double _top = 88; // room for the logo
  static const double _gap = 16;
  static const double _scale = 3; // about 216 dpi

  TextStyle _style(ExportStyle s) {
    switch (s) {
      case ExportStyle.title:
        return const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF000000), height: 1.6);
      case ExportStyle.subtitle:
        return const TextStyle(fontSize: 14, color: Color(0xFF444444), height: 1.6);
      case ExportStyle.label:
        return const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF000000), height: 1.8);
      case ExportStyle.plain:
        return const TextStyle(fontSize: 16, color: Color(0xFF000000), height: 1.8);
      case ExportStyle.ayah:
      case ExportStyle.option:
        return const TextStyle(fontSize: 20, color: Color(0xFF000000), height: 2.0);
      case ExportStyle.formTable:
        return const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF000000), height: 1.6);
      case ExportStyle.modelTitle:
      case ExportStyle.keyTitle:
        return const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF000000), height: 1.8);
      case ExportStyle.note:
        return const TextStyle(fontSize: 12, color: Color(0xFF555555), height: 1.7);
      case ExportStyle.mushafAnswer:
        // Drawn from the mushaf page, never set as text.
        return const TextStyle(fontSize: 16, color: Color(0xFF000000), height: 1.8);
    }
  }

  TextPainter _painter(List<ExportLine> lines, {TextAlign align = TextAlign.right}) {
    final spans = <TextSpan>[];
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      spans.add(TextSpan(
        text: i == lines.length - 1 ? l.text : '${l.text}\n',
        style: _style(l.style),
      ));
    }
    final p = TextPainter(
      text: TextSpan(children: spans),
      textDirection: TextDirection.rtl,
      textAlign: align,
    );
    p.layout(minWidth: _pageW - 2 * _margin, maxWidth: _pageW - 2 * _margin);
    return p;
  }

  /// A block that is taller than one page (a long teacher answer) is split
  /// line by line so nothing is cut off. Normal blocks stay in one piece.
  List<TextPainter> _splitIfTooTall(List<ExportLine> block) {
    final whole = _painter(block);
    if (whole.height <= _pageH - 2 * _margin) return [whole];
    whole.dispose();
    return [for (final l in block) _painter([l])];
  }

  _Item _textItem(TextPainter p, {bool newPage = false}) =>
      _Item(p.height, (canvas, top) => p.paint(canvas, ui.Offset(_margin, top)), newPage: newPage);

  /// Name / grade / guardian signature: one row, solid teal borders, empty
  /// cells to write in. Labels start at the right edge of each cell.
  _Item _formItem(List<TextPainter> keep) {
    const rowH = 40.0;
    final w = _pageW - 2 * _margin;
    final total = ExamSheetStyle.formWidths.fold<int>(0, (a, b) => a + b);
    final widths = [for (final x in ExamSheetStyle.formWidths) w * x / total];
    final labels = <TextPainter>[];
    for (final text in ExamSheetStyle.formLabels) {
      final tp = TextPainter(
        text: TextSpan(text: text, style: _style(ExportStyle.formTable)),
        textDirection: TextDirection.rtl,
      )..layout();
      labels.add(tp);
      keep.add(tp);
    }
    return _Item(rowH, (canvas, top) {
      final line = ui.Paint()
        ..color = const ui.Color(ExamSheetStyle.tealArgb)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.2;
      canvas.drawRect(ui.Rect.fromLTWH(_margin, top, w, rowH), line);
      // Cell 0 is the rightmost one.
      var right = _margin + w;
      for (var i = 0; i < widths.length; i++) {
        final left = right - widths[i];
        if (i > 0) {
          canvas.drawLine(ui.Offset(right, top), ui.Offset(right, top + rowH), line);
        }
        final tp = labels[i];
        tp.paint(canvas, ui.Offset(right - 8 - tp.width, top + (rowH - tp.height) / 2));
        right = left;
      }
    });
  }

  Future<Uint8List> build(
    ExamExportContent content,
    ExamSheet sheet, {
    MushafBandRenderer? bands,
    String Function(int surahNumber)? surahName,
  }) async {
    final keep = <TextPainter>[]; // disposed at the end
    final bandImages = <MushafBand>[]; // disposed at the end
    TextPainter track(TextPainter p) {
      keep.add(p);
      return p;
    }

    final teacher = sheet.teacherName.isEmpty
        ? null
        : track(TextPainter(
            text: TextSpan(
              text: sheet.teacherName,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(ExamSheetStyle.tealArgb), height: 1.6),
            ),
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
          )..layout(minWidth: _pageW - 2 * _margin, maxWidth: _pageW - 2 * _margin));

    final items = <_Item>[
      _textItem(track(_painter([ExportLine(content.title, ExportStyle.title)], align: TextAlign.center))),
      if (teacher != null) _textItem(teacher),
      _textItem(track(_painter([ExportLine(content.subtitle, ExportStyle.subtitle)], align: TextAlign.center))),
      if (content.showForm) _formItem(keep),
    ];
    var modelsSeen = 0;
    // Text lines of one block go on the sheet as one item, so a question is
    // never split between two pages; a long one is split line by line.
    void addTextLines(List<ExportLine> lines) {
      if (lines.isEmpty) return;
      for (final part in _splitIfTooTall(lines).map(track)) {
        items.add(_textItem(part));
      }
    }

    for (final b in content.blocks) {
      if (b.length == 1 && b.first.style == ExportStyle.formTable) {
        items.add(_formItem(keep));
        continue;
      }
      final isModelTitle = b.length == 1 && b.first.style == ExportStyle.modelTitle;
      final isKeyTitle = b.length == 1 && b.first.style == ExportStyle.keyTitle;
      if (isModelTitle || isKeyTitle) {
        final part = track(_painter(b));
        items.add(_textItem(part, newPage: isKeyTitle || (isModelTitle && modelsSeen > 0)));
        if (isModelTitle) modelsSeen++;
        continue;
      }
      // Teacher copy: the answer is drawn from the printed mushaf page in place
      // of its text lines. The question's own lines stay as text around it.
      final pending = <ExportLine>[];
      for (final line in b) {
        if (line.band == null) {
          pending.add(line);
          continue;
        }
        addTextLines(pending);
        pending.clear();
        final renderer = bands;
        if (renderer == null) continue;
        final rendered = await renderer.render(
          line.band!,
          width: _pageW - 2 * _margin,
          pixelRatio: _scale,
        );
        bandImages.addAll(rendered);
        for (final page in rendered) {
          final surah = surahName?.call(page.surah) ?? '${page.surah}';
          items.add(_bandItem(
            page,
            keep,
            above: page.continuesBefore ? 'تابع - صفحة ${_digits(page.page)}' : null,
            below: page.continuesBefore ? null : 'صفحة ${_digits(page.page)} - سورة $surah',
          ));
        }
      }
      addTextLines(pending);
    }

    // Place whole items on pages; an item is never split. Every page keeps
    // the same top margin so the logo never touches the text.
    final pages = <List<(_Item, double)>>[[]];
    var y = _top;
    for (final it in items) {
      if ((it.newPage || y + it.height > _pageH - _margin) && pages.last.isNotEmpty) {
        pages.add([]);
        y = _top;
      }
      pages.last.add((it, y));
      y += it.height + _gap;
    }

    // Logo: decoded once, drawn top left on every page.
    ui.Image? logo;
    final logoBytes = sheet.logo;
    if (logoBytes != null) {
      try {
        final codec = await ui.instantiateImageCodec(logoBytes);
        logo = (await codec.getNextFrame()).image;
        codec.dispose();
      } catch (_) {
        logo = null;
      }
    }

    final doc = pw.Document();
    for (final page in pages) {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.scale(_scale);
      canvas.drawRect(
        const ui.Rect.fromLTWH(0, 0, _pageW, _pageH),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
      // Double page border.
      final outer = ui.Paint()
        ..color = const ui.Color(ExamSheetStyle.tealArgb)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.6;
      final inner = ui.Paint()
        ..color = const ui.Color(ExamSheetStyle.tealArgb)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 0.8;
      canvas.drawRect(const ui.Rect.fromLTWH(20, 20, _pageW - 40, _pageH - 40), outer);
      canvas.drawRect(const ui.Rect.fromLTWH(25, 25, _pageW - 50, _pageH - 50), inner);
      if (logo != null) {
        // Fit inside a 54 x 54 box at the top left, keeping the shape.
        final lw = logo.width.toDouble();
        final lh = logo.height.toDouble();
        final k = 54 / (lw > lh ? lw : lh);
        canvas.drawImageRect(
          logo,
          ui.Rect.fromLTWH(0, 0, lw, lh),
          ui.Rect.fromLTWH(34, 34, lw * k, lh * k),
          ui.Paint()..filterQuality = ui.FilterQuality.high,
        );
      }
      for (final (item, top) in page) {
        item.paint(canvas, top);
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage((_pageW * _scale).round(), (_pageH * _scale).round());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      if (data == null) throw StateError('تعذر رسم صفحة PDF.');
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.fill),
      ));
    }
    logo?.dispose();
    for (final band in bandImages) {
      band.image.dispose();
    }
    for (final p in keep) {
      p.dispose();
    }
    return doc.save();
  }

  /// Arabic-Indic digits, as the app writes page and ayah numbers.
  static String _digits(int n) {
    const d = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    return '$n'.split('').map((c) => d[int.parse(c)]).join();
  }

  /// One printed page of an answer, drawn from the mushaf page files at the
  /// sheet's full width, with the page number written under it (or a
  /// "continues" line above it when the answer runs on from an earlier page).
  _Item _bandItem(
    MushafBand band,
    List<TextPainter> keep, {
    required String? above,
    required String? below,
  }) {
    final contentW = _pageW - 2 * _margin;
    final aboveTp = above == null
        ? null
        : (TextPainter(
            text: TextSpan(text: above, style: _style(ExportStyle.note)),
            textDirection: TextDirection.rtl,
          )..layout(minWidth: contentW, maxWidth: contentW));
    final belowTp = below == null
        ? null
        : (TextPainter(
            text: TextSpan(text: below, style: _style(ExportStyle.note)),
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
          )..layout(minWidth: contentW, maxWidth: contentW));
    if (aboveTp != null) keep.add(aboveTp);
    if (belowTp != null) keep.add(belowTp);
    final aboveH = aboveTp == null ? 0.0 : aboveTp.height + 4;
    final belowH = belowTp == null ? 0.0 : belowTp.height + 6;
    // The picture is fitted inside what is left of a fresh page, so a whole
    // printed page never runs past the sheet's border.
    final maxH = _pageH - _top - _margin - aboveH - belowH;
    var w = contentW;
    var h = w * band.aspect;
    if (h > maxH) {
      h = maxH;
      w = h / band.aspect;
    }
    return _Item(aboveH + h + belowH, (canvas, top) {
      var y = top;
      if (aboveTp != null) {
        aboveTp.paint(canvas, ui.Offset(_margin, y));
        y += aboveH;
      }
      final x = _margin + (contentW - w) / 2;
      canvas.drawImageRect(
        band.image,
        ui.Rect.fromLTWH(0, 0, band.image.width.toDouble(), band.image.height.toDouble()),
        ui.Rect.fromLTWH(x, y, w, h),
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
      // A hairline so the page's own paper colour reads as a page.
      canvas.drawRect(
        ui.Rect.fromLTWH(x, y, w, h),
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 0.5
          ..color = const ui.Color(0xFFE3DFD3),
      );
      y += h;
      if (belowTp != null) {
        belowTp.paint(canvas, ui.Offset(_margin, y + 6));
      }
    });
  }
}

class _Item {
  _Item(this.height, this.paint, {this.newPage = false});
  final double height;
  final void Function(ui.Canvas canvas, double top) paint;
  final bool newPage;
}
