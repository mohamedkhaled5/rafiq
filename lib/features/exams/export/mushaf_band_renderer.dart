import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:qvp_flutter/qvp_flutter.dart';

/// A passage of the teacher copy, drawn the way the mushaf page prints it.
///
/// Nothing here re-types or re-breaks Quran text: the printed page ships as a
/// vector page file, so the answer is drawn from the same file the reader draws
/// and cropped to the lines the passage occupies.
class MushafAnswerRange {
  const MushafAnswerRange({
    required this.startSurah,
    required this.startAyah,
    required this.endSurah,
    required this.endAyah,
  });

  final int startSurah;
  final int startAyah;
  final int endSurah;
  final int endAyah;
}

/// One printed page of an answer: the picture, the page it came from, how many
/// printed lines it shows, and whether the answer runs on from an earlier page
/// or continues on a later one.
class MushafBand {
  const MushafBand({
    required this.image,
    required this.page,
    required this.surah,
    required this.lines,
    required this.continuesBefore,
    required this.continuesAfter,
  });

  final ui.Image image;
  final int page;

  /// The surah of the band's first line.
  final int surah;
  final int lines;
  final bool continuesBefore;
  final bool continuesAfter;

  /// height / width of the picture, so a caller keeps the printed proportions.
  double get aspect => image.height / image.width;
}

/// Renders the printed mushaf pages the reader uses, cropped to a passage.
///
/// The engine, the atlas and the page files are the ones the mushaf reader
/// loads, so what comes out matches what the app shows line for line.
class MushafBandRenderer {
  /// Same padding and spacing as the reader (mushaf_reader_screen.dart).
  static const double _padTop = 12;
  static const double _padBottom = 12;
  static const double _padSide = 10;

  /// The reader's paper and ink.
  static const int paper = 0xFFFFFDF7;
  static const int ink = 0xFF231F20;

  QvpEngine? _engine;
  QvpAtlas? _atlas;

  /// Opens the engine and reads the atlas once. Safe to call again.
  Future<void> open() async {
    _engine ??= QvpEngine.open();
    if (_atlas == null) {
      final data = await rootBundle.load('assets/mushaf/pages/atlas.qva');
      _atlas = _engine!.loadAtlas(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    }
  }

  /// One picture per printed page the range touches, from the first line of
  /// [MushafAnswerRange.startAyah] to the last line of its end ayah.
  ///
  /// [width] is the picture's width in logical px; the height follows the
  /// number of printed lines, so the passage keeps the printed proportions.
  Future<List<MushafBand>> render(
    MushafAnswerRange range, {
    required double width,
    double pixelRatio = 3,
  }) async {
    await open();
    final atlas = _atlas!;
    final engine = _engine!;
    final firstPage = atlas.pageOf(range.startSurah, range.startAyah);
    final lastPage = atlas.pageOf(range.endSurah, range.endAyah);
    if (firstPage == null || lastPage == null) {
      throw StateError('تعذر تحديد صفحة المصحف لهذا السؤال.');
    }
    final bands = <MushafBand>[];
    for (var page = firstPage; page <= lastPage; page++) {
      bands.add(await _renderPage(
        engine,
        page,
        range,
        width: width,
        pixelRatio: pixelRatio,
        isFirstPage: page == firstPage,
        isLastPage: page == lastPage,
      ));
    }
    return bands;
  }

  Future<MushafBand> _renderPage(
    QvpEngine engine,
    int pageNumber,
    MushafAnswerRange range, {
    required double width,
    required double pixelRatio,
    required bool isFirstPage,
    required bool isLastPage,
  }) async {
    final name = pageNumber.toString().padLeft(3, '0');
    final data = await rootBundle.load('assets/mushaf/pages/$name.qvp');
    final page = engine.loadPage(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    try {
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

      var firstLine = 0;
      var lastLine = page.lines.isEmpty ? 0 : page.lines.length - 1;
      if (page.ayahs.isNotEmpty) {
        final startIndex = isFirstPage
            ? _fragmentIndex(page, range.startSurah, range.startAyah, first: true)
            : 0;
        final endIndex = isLastPage
            ? _fragmentIndex(page, range.endSurah, range.endAyah, first: false)
            : page.ayahs.length - 1;
        firstLine = _lineOf(page, startIndex);
        lastLine = _lineOf(page, endIndex);
        // A passage that opens a surah keeps the printed surah name and
        // basmalah above it, the way the page shows them.
        if (isFirstPage && range.startAyah == 1) {
          while (firstLine > 0 && page.lines[firstLine - 1].isHeader) {
            firstLine--;
          }
        }
      }
      if (lastLine < firstLine) lastLine = firstLine;

      // A line's slot in the layout; the printed band is the fallback when the
      // layout does not list one.
      double slotTop(int i) => i < slots.length
          ? slots[i].$1
          : (i < page.lines.length ? layout.offsetY + layout.scale * page.lines[i].bandY0 : 0);
      double slotBottom(int i) => i < slots.length
          ? slots[i].$2
          : (i < page.lines.length ? layout.offsetY + layout.scale * page.lines[i].bandY1 : viewportH);

      final top = slotTop(firstLine).clamp(0.0, viewportH).toDouble();
      final bottom = slotBottom(lastLine).clamp(top + 1, viewportH).toDouble();
      final height = bottom - top;

      final draws = page.layoutDrawList(bandTop: top, bandBottom: bottom);
      final placements = page.layoutPlacements();
      final scale = layout.scale;

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.scale(pixelRatio);
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, width, height),
        ui.Paint()..color = const ui.Color(paper),
      );
      canvas.translate(0, -top);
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

      var surah = range.startSurah;
      for (final word in page.words) {
        if (word.lineIndex >= firstLine) {
          surah = word.surah;
          break;
        }
      }
      return MushafBand(
        image: image,
        page: pageNumber,
        surah: surah,
        lines: lastLine - firstLine + 1,
        continuesBefore: !isFirstPage,
        continuesAfter: !isLastPage,
      );
    } finally {
      page.dispose();
    }
  }

  /// The printed line (index into [QvpPage.lines]) the fragment at [index] sits on.
  int _lineOf(QvpPage page, int index) {
    final fragment = page.ayahs[index];
    final word = fragment.firstWord + (fragment.nWords > 0 ? fragment.nWords - 1 : 0);
    if (word < 0 || word >= page.words.length) return 0;
    return page.words[word].lineIndex;
  }

  /// The fragment of (surah, ayah) on this page: the first one for a passage's
  /// start, the last one for its end. Falls back to the page edge when the ayah
  /// is not printed here.
  int _fragmentIndex(QvpPage page, int surah, int ayah, {required bool first}) {
    var found = -1;
    for (var i = 0; i < page.ayahs.length; i++) {
      final a = page.ayahs[i];
      if (a.surah == surah && a.ayah == ayah) {
        if (first) return i;
        found = i;
      }
    }
    if (found >= 0) return found;
    return first ? 0 : page.ayahs.length - 1;
  }

  /// Frees the engine and the atlas. Pictures already returned stay valid.
  void dispose() {
    _atlas?.dispose();
    _atlas = null;
    _engine?.dispose();
    _engine = null;
  }
}
