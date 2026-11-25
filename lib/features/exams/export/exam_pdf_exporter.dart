import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:rafiq/features/exams/export/exam_export_content.dart';

/// Builds an A4 PDF. Every page is drawn with Flutter's own text engine (the
/// same one that shows the exam on screen) and placed in the PDF as an image,
/// so Arabic letter joining and the Quran marks look exactly as in the app.
/// The text in the PDF is therefore not selectable.
class ExamPdfExporter {
  static const double _pageW = 595;
  static const double _pageH = 842;
  static const double _margin = 48;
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
      case ExportStyle.modelTitle:
        return const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF000000), height: 1.8);
      case ExportStyle.note:
        return const TextStyle(fontSize: 12, color: Color(0xFF555555), height: 1.7);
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

  Future<Uint8List> build(ExamExportContent content) async {
    final items = <TextPainter>[
      _painter([ExportLine(content.title, ExportStyle.title)], align: TextAlign.center),
      _painter([ExportLine(content.subtitle, ExportStyle.subtitle)], align: TextAlign.center),
    ];
    // Items that must start a new page: the title of the 2nd, 3rd... model.
    final newPageItems = <TextPainter>{};
    var modelsSeen = 0;
    for (final b in content.blocks) {
      final isModelTitle = b.length == 1 && b.first.style == ExportStyle.modelTitle;
      final parts = _splitIfTooTall(b);
      if (isModelTitle) {
        if (modelsSeen > 0) newPageItems.add(parts.first);
        modelsSeen++;
      }
      items.addAll(parts);
    }

    // Place whole items on pages; an item is never split.
    final pages = <List<(TextPainter, double)>>[[]];
    var y = _margin;
    for (final p in items) {
      final h = p.height;
      if ((newPageItems.contains(p) || y + h > _pageH - _margin) && pages.last.isNotEmpty) {
        pages.add([]);
        y = _margin;
      }
      pages.last.add((p, y));
      y += h + _gap;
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
      for (final (painter, top) in page) {
        painter.paint(canvas, ui.Offset(_margin, top));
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
    for (final p in items) {
      p.dispose();
    }
    return doc.save();
  }
}
