import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:qvp_flutter/qvp_flutter.dart';
import 'package:rafiq/features/mutashabihat_export/domain/mut_export_content.dart';

/// One printed picture of an ayah: the lines it occupies on one page, cropped
/// to the ayah itself.
class MutMushafBand {
  const MutMushafBand({
    required this.image,
    required this.page,
    required this.continuesBefore,
    required this.continuesAfter,
  });

  final ui.Image image;

  /// The printed page the picture came from.
  final int page;

  /// True when the ayah began on an earlier page, or runs on to a later one.
  final bool continuesBefore;
  final bool continuesAfter;

  double get aspect => image.height / image.width;
}

/// Draws an ayah the way the printed mushaf page shows it, with the app's
/// yellow and red behind the words that differ.
///
/// It opens the same engine, atlas and page files the reader draws from, and
/// uses the reader's own layout numbers, so nothing here re-types or re-breaks
/// Quran text. Separate from the exam teacher-copy renderer on purpose: that
/// one draws a passage between two ayahs, this one draws exactly one ayah.
class MutMushafAyahRenderer {
  static const double _padTop = 12;
  static const double _padBottom = 12;
  static const double _padSide = 10;

  /// The reader's paper and ink, and the app's two mark colours.
  static const int paper = 0xFFFFFDF7;
  static const int ink = 0xFF231F20;
  static const int yellow = 0xFFFFE082;
  static const int red = 0xFFFFCDD2;

  QvpEngine? _engine;
  QvpAtlas? _atlas;

  Future<void> open() async {
    _engine ??= QvpEngine.open();
    if (_atlas == null) {
      final data = await rootBundle.load('assets/mushaf/pages/atlas.qva');
      _atlas = _engine!.loadAtlas(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    }
  }

  /// One picture per printed page the ayah touches, at [width] logical px.
  /// [pixelRatio] 3 is about 216 dpi.
  Future<List<MutMushafBand>> render(
    MutExportAyah ayah, {
    required double width,
    double pixelRatio = 3,
  }) async {
    await open();
    final atlas = _atlas!;
    final first = atlas.pageOf(ayah.surah, ayah.ayah);
    if (first == null) return const [];
    final bands = <MutMushafBand>[];
    var page = first;
    while (true) {
      final band = await _renderPage(page, ayah, width: width, pixelRatio: pixelRatio);
      if (band == null) break;
      bands.add(band);
      // An ayah runs over at most a couple of pages; stop as soon as the next
      // page has no part of it.
      if (page - first >= 2 || !band.continuesAfter) break;
      page++;
    }
    return bands;
  }

  Future<MutMushafBand?> _renderPage(
    int pageNumber,
    MutExportAyah ayah, {
    required double width,
    required double pixelRatio,
  }) async {
    final engine = _engine!;
    final name = pageNumber.toString().padLeft(3, '0');
    final data = await rootBundle.load('assets/mushaf/pages/$name.qvp');
    final page = engine.loadPage(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    try {
      // The parts of this ayah printed on this page.
      final parts = <QvpAyahInfo>[
        for (final a in page.ayahs)
          if (a.surah == ayah.surah && a.ayah == ayah.ayah) a,
      ];
      if (parts.isEmpty) return null;

      final viewportH = width * page.height / page.width;
      final layout = page.layout(QvpLayoutSpec(
        viewportW: width,
        viewportH: viewportH,
        padTop: _padTop,
        padBottom: _padBottom,
        padLeft: _padSide,
        padRight: _padSide,
        lineSpacing: 1,
        fillHeight: false,
      ));
      final slots = layout.slots;
      final scale = layout.scale;

      int lineOfWord(int index) {
        if (index < 0 || index >= page.words.length) return 0;
        return page.words[index].lineIndex;
      }

      var firstLine = lineOfWord(parts.first.firstWord);
      final lastPart = parts.last;
      final lastWordIndex =
          lastPart.firstWord + (lastPart.nWords > 0 ? lastPart.nWords - 1 : 0);
      var lastLine = lineOfWord(lastWordIndex);
      // An ayah that opens a surah keeps the printed surah name and basmalah
      // above it, the way the page shows them.
      if (ayah.ayah == 1) {
        while (firstLine > 0 && page.lines[firstLine - 1].isHeader) {
          firstLine--;
        }
      }
      if (lastLine < firstLine) lastLine = firstLine;

      double slotTop(int i) => i < slots.length
          ? slots[i].$1
          : (i < page.lines.length
                ? layout.offsetY + scale * page.lines[i].bandY0
                : 0);
      double slotBottom(int i) => i < slots.length
          ? slots[i].$2
          : (i < page.lines.length
                ? layout.offsetY + scale * page.lines[i].bandY1
                : viewportH);

      final top = slotTop(firstLine).clamp(0.0, viewportH).toDouble();
      final bottom = slotBottom(lastLine).clamp(top + 1, viewportH).toDouble();
      final height = bottom - top;

      final draws = page.layoutDrawList(bandTop: top, bandBottom: bottom);
      final placements = page.layoutPlacements();

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.scale(pixelRatio);
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, width, height),
        ui.Paint()..color = const ui.Color(paper),
      );
      canvas.translate(0, -top);

      // The marks first, so the ink sits on top of them.
      for (final w in page.words) {
        if (w.surah != ayah.surah || w.ayah != ayah.ayah) continue;
        final at = w.word - 1;
        if (at < 0 || at >= ayah.words.length) continue;
        final mark = ayah.words[at].mark;
        if (mark == MutMarkKind.none) continue;
        final color = mark == MutMarkKind.changed ? yellow : red;
        final lineTop = slotTop(w.lineIndex);
        final lineBottom = slotBottom(w.lineIndex);
        canvas.drawRect(
          ui.Rect.fromLTRB(
            layout.offsetX + (w.x0 - 1.2) * scale,
            lineTop,
            layout.offsetX + (w.x1 + 1.2) * scale,
            lineBottom,
          ),
          ui.Paint()..color = ui.Color(color),
        );
      }

      final paint = ui.Paint()
        ..color = const ui.Color(ink)
        ..isAntiAlias = true;
      for (final draw in draws) {
        final placement = draw.placement < placements.length
            ? placements[draw.placement]
            : QvpPlacement.identity;
        canvas.save();
        canvas.translate(
          layout.offsetX + placement.dx * scale,
          layout.offsetY + placement.dy * scale,
        );
        canvas.scale(scale * placement.kx, scale * placement.ky);
        canvas.drawPath(page.path(draw.path), paint);
        canvas.restore();
      }

      final picture = recorder.endRecording();
      final image = await picture.toImage(
        (width * pixelRatio).round(),
        (height * pixelRatio).round(),
      );
      picture.dispose();

      return MutMushafBand(
        image: image,
        page: pageNumber,
        continuesBefore: parts.first.fragment > 1,
        continuesAfter: parts.last.fragment < parts.last.fragments,
      );
    } finally {
      page.dispose();
    }
  }

  void dispose() {
    _atlas?.dispose();
    _atlas = null;
    _engine?.dispose();
    _engine = null;
  }
}
