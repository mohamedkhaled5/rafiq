import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:rafiq/features/exams/data/exam_sheet_settings.dart';
import 'package:rafiq/features/exams/export/exam_sheet_style.dart';
import 'package:rafiq/features/mutashabihat_export/data/mut_export_options.dart';
import 'package:rafiq/features/mutashabihat_export/domain/mut_export_content.dart';
import 'package:rafiq/features/mutashabihat_export/export/mut_mushaf_ayah_renderer.dart';

/// Builds an A4 PDF of the mutashabihat. Every page is drawn with Flutter's
/// own text engine (the one that shows the screen) and placed in the PDF as one
/// image, so Arabic joining, the Quran marks and the yellow/red behind the words
/// look exactly as in the app. The text in the PDF is therefore not selectable,
/// the same as the exam export.
class MutExportPdf {
  static const double _pageW = 595;
  static const double _pageH = 842;
  static const double _margin = 48;
  static const double _top = 88; // room for the logo
  static const double _scale = 3; // about 216 dpi

  static const double _contentW = _pageW - 2 * _margin;
  static const double _bodyH = _pageH - _top - _margin;

  static const Color _inkColor = Color(0xFF1A1A1A);
  static const Color _greyColor = Color(0xFF555555);
  static const Color _yellow = Color(0xFFFFE082);
  static const Color _red = Color(0xFFFFCDD2);

  TextStyle _baseStyle(double pt) =>
      TextStyle(fontSize: pt, color: _inkColor, height: 2.0);

  /// The style of one marked word, or null for a plain one. With
  /// [MutMarkStyle.colorAndWeight] a different word is bold with a solid
  /// underline and an extra one bold with a dotted underline, so a
  /// black-and-white print still shows both and tells them apart.
  TextStyle? _markStyle(MutMarkKind mark, MutExportOptions o) {
    final heavy = o.markStyle == MutMarkStyle.colorAndWeight;
    switch (mark) {
      case MutMarkKind.none:
        return null;
      case MutMarkKind.changed:
        return TextStyle(
          backgroundColor: _yellow,
          fontWeight: FontWeight.bold,
          decoration: heavy ? TextDecoration.underline : TextDecoration.none,
          decorationStyle: TextDecorationStyle.solid,
          decorationColor: const Color(0xFF1A1A1A),
        );
      case MutMarkKind.extra:
        return TextStyle(
          backgroundColor: _red,
          fontWeight: heavy ? FontWeight.bold : FontWeight.normal,
          decoration: heavy ? TextDecoration.underline : TextDecoration.none,
          decorationStyle: TextDecorationStyle.dotted,
          decorationColor: const Color(0xFF1A1A1A),
        );
    }
  }

  /// A line of words, each with its own mark, laid out right to left.
  TextPainter _wordsPainter(
    List<MutExportWord> words,
    MutExportOptions o, {
    double pt = 12,
    TextAlign align = TextAlign.right,
    Color color = _inkColor,
    bool bold = false,
    double height = 1.7,
  }) {
    final spans = <InlineSpan>[];
    for (var i = 0; i < words.length; i++) {
      if (i > 0) spans.add(const TextSpan(text: ' '));
      spans.add(TextSpan(text: words[i].text, style: _markStyle(words[i].mark, o)));
    }
    final p = TextPainter(
      text: TextSpan(
        style: TextStyle(
          fontSize: pt,
          color: color,
          height: height,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
        children: spans,
      ),
      textDirection: TextDirection.rtl,
      textAlign: align,
    )..layout(minWidth: _contentW, maxWidth: _contentW);
    return p;
  }

  TextPainter _plainPainter(
    String text, {
    double pt = 12,
    Color color = _inkColor,
    bool bold = false,
    TextAlign align = TextAlign.right,
    double height = 1.7,
  }) {
    return TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: pt,
          color: color,
          height: height,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: align,
    )..layout(minWidth: _contentW, maxWidth: _contentW);
  }

  /// One ayah as one justified paragraph, with the app's colours behind the
  /// words that differ.
  TextPainter _ayahPainter(MutExportAyah a, MutExportOptions o) {
    final spans = <InlineSpan>[];
    for (var i = 0; i < a.words.length; i++) {
      if (i > 0) spans.add(const TextSpan(text: ' '));
      spans.add(TextSpan(text: a.words[i].text, style: _markStyle(a.words[i].mark, o)));
    }
    return TextPainter(
      text: TextSpan(style: _baseStyle(o.fontPt), children: spans),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.justify,
    )..layout(minWidth: _contentW, maxWidth: _contentW);
  }

  Future<Uint8List> build(
    MutExportDoc doc,
    MutExportOptions options, {
    MutMushafAyahRenderer? mushaf,
    ExamSheet sheet = const ExamSheet(),
    void Function(String label, double? value)? onProgress,
  }) async {
    final keep = <TextPainter>[]; // disposed at the end
    TextPainter track(TextPainter p) {
      keep.add(p);
      return p;
    }

    final mushafRenderer = options.ayahStyle == MutAyahStyle.mushafPage ? mushaf : null;
    final useMushaf = mushafRenderer != null;

    // The printed pictures first: they are needed before the pages are laid out.
    final bands = <MutExportAyah, List<MutMushafBand>>{};
    if (mushafRenderer != null) {
      await mushafRenderer.open();
      final all = [for (final g in doc.groups) ...g.ayahs];
      var done = 0;
      for (final a in all) {
        final list = await mushafRenderer.render(a, width: _contentW, pixelRatio: _scale);
        if (list.isNotEmpty) bands[a] = list;
        done++;
        onProgress?.call('برسم الآيات من صفحة المصحف (${arDigits(done)} من ${arDigits(all.length)})', null);
      }
    }

    final pieces = <_Piece>[];

    // ---- header ----
    pieces.add(_textPiece(
      track(_plainPainter(doc.title, pt: 23, bold: true, align: TextAlign.center, height: 1.5)),
      gapAfter: 2,
    ));
    if (sheet.teacherName.isNotEmpty) {
      pieces.add(_textPiece(
        track(_plainPainter(
          sheet.teacherName,
          pt: 16,
          color: const Color(ExamSheetStyle.tealArgb),
          bold: true,
          align: TextAlign.center,
          height: 1.6,
        )),
        gapAfter: 2,
      ));
    }
    pieces.add(_textPiece(
      track(_plainPainter(doc.subtitle, pt: 12, color: _greyColor, align: TextAlign.center)),
      gapAfter: 4,
    ));
    if (doc.legend.isNotEmpty) {
      pieces.add(_textPiece(
        track(_wordsPainter(doc.legend, options, pt: 11.5, align: TextAlign.center)),
        gapAfter: 4,
      ));
    }
    pieces.add(_rulePiece(gapAfter: 14));

    // ---- groups ----
    var first = true;
    for (final g in doc.groups) {
      final parts = <_Piece>[];
      parts.add(_textPiece(
        track(_plainPainter(g.title, pt: 16, bold: true, height: 1.6)),
        gapAfter: 0,
      ));
      parts.add(_textPiece(
        track(_plainPainter(g.subtitle, pt: 11.5, color: _greyColor)),
        gapAfter: 6,
      ));
      for (var k = 0; k < g.ayahs.length; k++) {
        final a = g.ayahs[k];
        parts.add(_textPiece(
          track(_plainPainter(a.label(doc.surahName(a.surah)), pt: 10.5, color: _greyColor, height: 1.5)),
          gapAfter: 1,
        ));
        final list = bands[a];
        if (useMushaf && list != null) {
          for (final band in list) {
            if (band.continuesBefore) {
              parts.add(_textPiece(
                track(_plainPainter('تابع • صفحة ${arDigits(band.page)}', pt: 9.5, color: _greyColor, height: 1.4)),
                gapAfter: 1,
              ));
            }
            parts.add(_imagePiece(band));
          }
        } else {
          parts.add(_textPiece(track(_ayahPainter(a, options)), gapAfter: 2));
        }
        if (k < g.ayahs.length - 1) parts.add(_dividerPiece());
      }
      parts.add(_spacerPiece(14));

      final total = parts.fold<double>(0, (s, p) => s + p.height);
      final newPage = options.groupPerPage && !first;
      first = false;
      if (total <= _bodyH) {
        pieces.add(_Piece(total, (canvas, top) {
          var y = top;
          for (final p in parts) {
            p.paint(canvas, y);
            y += p.height;
          }
        }, newPage: newPage));
      } else {
        // One group taller than a page: it splits at its ayahs.
        parts.first.newPage = newPage;
        pieces.addAll(parts);
      }
    }

    // ---- index page ----
    if (options.indexPage && doc.index.isNotEmpty) {
      pieces.addAll(_indexPieces(doc, track, newPage: true));
    }

    // ---- paginate ----
    final pages = <List<(_Piece, double)>>[[]];
    var y = _top;
    for (final it in pieces) {
      if ((it.newPage || y + it.height > _pageH - _margin) && pages.last.isNotEmpty) {
        pages.add([]);
        y = _top;
      }
      pages.last.add((it, y));
      y += it.height;
    }

    // ---- draw ----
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

    final totalPages = pages.length;
    final doc_ = pw.Document();
    for (var n = 0; n < pages.length; n++) {
      onProgress?.call('بجهّز صفحة ${arDigits(n + 1)} من ${arDigits(totalPages)}', totalPages == 0 ? null : n / totalPages);
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.scale(_scale);
      canvas.drawRect(
        const ui.Rect.fromLTWH(0, 0, _pageW, _pageH),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
      canvas.drawRect(
        const ui.Rect.fromLTWH(22, 22, _pageW - 44, _pageH - 44),
        ui.Paint()
          ..color = const ui.Color(ExamSheetStyle.tealArgb)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
      if (logo != null) {
        final lw = logo.width.toDouble();
        final lh = logo.height.toDouble();
        final k = 54 / (lw > lh ? lw : lh);
        canvas.drawImageRect(
          logo,
          ui.Rect.fromLTWH(0, 0, lw, lh),
          ui.Rect.fromLTWH(34, 30, lw * k, lh * k),
          ui.Paint()..filterQuality = ui.FilterQuality.high,
        );
      }
      for (final (item, top) in pages[n]) {
        item.paint(canvas, top);
      }
      // Page number at the foot of the sheet.
      final foot = TextPainter(
        text: TextSpan(
          text: 'صفحة ${arDigits(n + 1)} من ${arDigits(totalPages)}',
          style: const TextStyle(fontSize: 10, color: _greyColor),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      foot.paint(canvas, ui.Offset((_pageW - foot.width) / 2, _pageH - 34));
      foot.dispose();

      final picture = recorder.endRecording();
      final image = await picture.toImage((_pageW * _scale).round(), (_pageH * _scale).round());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      if (data == null) throw StateError('تعذر رسم صفحة PDF.');
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      doc_.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.fill),
      ));
    }

    logo?.dispose();
    for (final band in bands.values) {
      for (final b in band) {
        b.image.dispose();
      }
    }
    for (final p in keep) {
      p.dispose();
    }
    return doc_.save();
  }

  /// The last page(s): every ayah of the sheet, one line each.
  List<_Piece> _indexPieces(MutExportDoc doc, TextPainter Function(TextPainter) track, {bool newPage = false}) {
    final out = <_Piece>[];
    final title = track(_plainPainter(doc.indexTitle, pt: 16, bold: true, height: 1.6));
    out.add(_textPiece(title, gapAfter: 8, newPage: newPage));
    final lines = <TextPainter>[];
    var used = title.height + 8;
    void flush() {
      if (lines.isEmpty) return;
      final spans = <InlineSpan>[];
      for (var i = 0; i < lines.length; i++) {
        final t = lines[i].text!.toPlainText();
        spans.add(TextSpan(text: i == lines.length - 1 ? t : '$t\n'));
      }
      final p = TextPainter(
        text: TextSpan(
          style: const TextStyle(fontSize: 11, color: _inkColor, height: 1.9),
          children: spans,
        ),
        textDirection: TextDirection.rtl,
      )..layout(minWidth: _contentW, maxWidth: _contentW);
      out.add(_Piece(p.height + 6, (canvas, top) => p.paint(canvas, ui.Offset(_margin, top))));
      for (final l in lines) {
        l.dispose();
      }
      lines.clear();
      used = 0;
    }

    for (final line in doc.index) {
      final p = TextPainter(
        text: TextSpan(text: line, style: const TextStyle(fontSize: 11, height: 1.9)),
        textDirection: TextDirection.rtl,
      )..layout(minWidth: _contentW, maxWidth: _contentW);
      if (used + p.height > _bodyH && lines.isNotEmpty) flush();
      lines.add(p);
      used += p.height;
    }
    flush();
    return out;
  }

  _Piece _textPiece(TextPainter p, {double gapAfter = 6, bool newPage = false}) =>
      _Piece(p.height + gapAfter, (canvas, top) => p.paint(canvas, ui.Offset(_margin, top)), newPage: newPage);

  _Piece _spacerPiece(double h) => _Piece(h, (canvas, top) {});

  /// A hairline between two ayahs of the same group.
  _Piece _dividerPiece() => _Piece(9, (canvas, top) {
    final y = top + 4;
    canvas.drawLine(
      ui.Offset(_margin, y),
      ui.Offset(_margin + _contentW, y),
      ui.Paint()
        ..color = const ui.Color(0xFFDDDDDD)
        ..strokeWidth = 0.7,
    );
  });

  /// The line under the header.
  _Piece _rulePiece({double gapAfter = 10}) => _Piece(6 + gapAfter, (canvas, top) {
    canvas.drawLine(
      ui.Offset(_margin, top + 2),
      ui.Offset(_margin + _contentW, top + 2),
      ui.Paint()
        ..color = const ui.Color(ExamSheetStyle.tealArgb)
        ..strokeWidth = 1.2,
    );
  });

  /// One printed ayah picture, kept to the sheet's width.
  _Piece _imagePiece(MutMushafBand band) {
    final h = _contentW * band.aspect;
    return _Piece(h + 4, (canvas, top) {
      canvas.drawImageRect(
        band.image,
        ui.Rect.fromLTWH(0, 0, band.image.width.toDouble(), band.image.height.toDouble()),
        ui.Rect.fromLTWH(_margin, top, _contentW, h),
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
    });
  }
}

class _Piece {
  _Piece(this.height, this.paint, {this.newPage = false});
  final double height;
  final void Function(ui.Canvas canvas, double top) paint;
  bool newPage;
}
