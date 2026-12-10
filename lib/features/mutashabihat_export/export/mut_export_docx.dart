import 'dart:convert';
import 'dart:typed_data';

import 'package:rafiq/core/export/zip_stored.dart';
import 'package:rafiq/features/exams/data/exam_sheet_settings.dart';
import 'package:rafiq/features/exams/export/exam_sheet_style.dart';
import 'package:rafiq/features/mutashabihat_export/data/mut_export_options.dart';
import 'package:rafiq/features/mutashabihat_export/domain/mut_export_content.dart';

/// Builds an editable Word file (.docx) of the mutashabihat: right-to-left
/// paragraphs, the Quran text as real runs, and the app's yellow and red as run
/// shading behind the words that differ, so the marks move with the words when
/// the file is edited. No packages: a .docx is a zip of XML parts.
class MutExportDocx {
  // Standard Windows Arabic font; Word falls back to its own if it is missing.
  static const _font = 'Traditional Arabic';

  static const _yellowHex = 'FFE082';
  static const _redHex = 'FFCDD2';
  static const _inkHex = '1A1A1A';
  static const _greyHex = '555555';

  String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  /// Run properties. The child order is the one Word expects.
  String _rPr({
    required num pt,
    bool bold = false,
    String? color,
    String? fill,
    String? underline,
  }) {
    final half = (pt * 2).round();
    return '<w:rPr><w:rFonts w:ascii="$_font" w:hAnsi="$_font" w:cs="$_font"/>'
        '${bold ? '<w:b/><w:bCs/>' : ''}'
        '${color != null ? '<w:color w:val="$color"/>' : ''}'
        '<w:sz w:val="$half"/><w:szCs w:val="$half"/>'
        '${underline != null ? '<w:u w:val="$underline"/>' : ''}'
        '${fill != null ? '<w:shd w:val="clear" w:color="auto" w:fill="$fill"/>' : ''}'
        '<w:rtl/></w:rPr>';
  }

  String _run(String text, {required num pt, bool bold = false, String? color, String? fill, String? underline}) =>
      '<w:r>${_rPr(pt: pt, bold: bold, color: color, fill: fill, underline: underline)}'
      '<w:t xml:space="preserve">${_esc(text)}</w:t></w:r>';

  String _p(
    String runs, {
    bool center = false,
    bool both = false,
    bool keepNext = false,
    bool pageBreak = false,
    int before = 0,
    int after = 60,
    bool rule = false,
  }) {
    return '<w:p><w:pPr>'
        '${keepNext ? '<w:keepNext/>' : ''}'
        '${pageBreak ? '<w:pageBreakBefore/>' : ''}'
        '${rule ? '<w:pBdr><w:bottom w:val="single" w:sz="4" w:space="1" w:color="DDDDDD"/></w:pBdr>' : ''}'
        '<w:spacing w:before="$before" w:after="$after"/>'
        '${center ? '<w:jc w:val="center"/>' : (both ? '<w:jc w:val="both"/>' : '')}'
        '<w:bidi/></w:pPr>$runs</w:p>';
  }

  /// One line of marked words: each word is its own run, so its shading and
  /// weight travel with it.
  String _markedRuns(List<MutExportWord> words, MutExportOptions o, {required num pt, String color = _inkHex}) {
    final heavy = o.markStyle == MutMarkStyle.colorAndWeight;
    final b = StringBuffer();
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      if (i > 0) b.write(_run(' ', pt: pt, color: color));
      switch (w.mark) {
        case MutMarkKind.none:
          b.write(_run(w.text, pt: pt, color: color));
        case MutMarkKind.changed:
          b.write(_run(
            w.text,
            pt: pt,
            bold: true,
            color: _inkHex,
            fill: _yellowHex,
            underline: heavy ? 'single' : null,
          ));
        case MutMarkKind.extra:
          b.write(_run(
            w.text,
            pt: pt,
            bold: heavy,
            color: _inkHex,
            fill: _redHex,
            underline: heavy ? 'dotted' : null,
          ));
      }
    }
    return b.toString();
  }

  String _documentXml(MutExportDoc doc, MutExportOptions o, ExamSheet sheet) {
    final b = StringBuffer();
    b.write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><w:body>');

    b.write(_p(_run(doc.title, pt: 21, bold: true), center: true, after: 40));
    if (sheet.teacherName.isNotEmpty) {
      b.write(_p(
        _run(sheet.teacherName, pt: 15, bold: true, color: ExamSheetStyle.tealHex),
        center: true,
        after: 40,
      ));
    }
    b.write(_p(_run(doc.subtitle, pt: 11, color: _greyHex), center: true, after: 60));
    if (doc.legend.isNotEmpty) {
      b.write(_p(_markedRuns(doc.legend, o, pt: 10.5), center: true, after: 160));
    }

    for (var i = 0; i < doc.groups.length; i++) {
      final g = doc.groups[i];
      b.write(_p(
        _run(g.title, pt: 15, bold: true),
        keepNext: true,
        pageBreak: o.groupPerPage && i > 0,
        after: 0,
      ));
      b.write(_p(_run(g.subtitle, pt: 10.5, color: _greyHex), keepNext: true, after: 100));
      for (var k = 0; k < g.ayahs.length; k++) {
        final a = g.ayahs[k];
        b.write(_p(
          _run(a.label(doc.surahName(a.surah)), pt: 9.5, color: _greyHex),
          keepNext: true,
          after: 20,
        ));
        b.write(_p(
          _markedRuns(a.words, o, pt: o.fontPt),
          both: true,
          keepNext: k < g.ayahs.length - 1,
          after: 40,
        ));
        if (k < g.ayahs.length - 1) {
          b.write(_p('', rule: true, after: 60));
        }
      }
      b.write(_p('', after: 140));
    }

    if (o.indexPage && doc.index.isNotEmpty) {
      b.write(_p(_run(doc.indexTitle, pt: 15, bold: true), pageBreak: true, after: 100));
      for (final line in doc.index) {
        b.write(_p(_run(line, pt: 10.5), after: 0));
      }
    }

    final hasLogo = sheet.logo != null;
    b.write('<w:sectPr>'
        '${hasLogo ? '<w:headerReference w:type="default" r:id="rIdHdr1"/>' : ''}'
        '<w:footerReference w:type="default" r:id="rIdFtr1"/>'
        '<w:pgSz w:w="11906" w:h="16838"/>'
        '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="708" w:footer="708" w:gutter="0"/>'
        '<w:pgBorders w:offsetFrom="page">'
        '${['top', 'left', 'bottom', 'right'].map((s) => '<w:$s w:val="single" w:sz="6" w:space="24" w:color="${ExamSheetStyle.tealHex}"/>').join()}'
        '</w:pgBorders><w:bidi/></w:sectPr></w:body></w:document>');
    return b.toString();
  }

  /// Foot of every page: «صفحة N من M», as Word's own fields so they stay right
  /// after an edit.
  String _footerXml() {
    final rp = _rPr(pt: 10, color: _greyHex);
    String field(String instr, String placeholder) =>
        '<w:fldSimple w:instr=" $instr "><w:r>$rp<w:t>$placeholder</w:t></w:r></w:fldSimple>';
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:ftr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:p><w:pPr><w:spacing w:before="0" w:after="0"/><w:jc w:val="center"/><w:bidi/></w:pPr>'
        '<w:r>$rp<w:t xml:space="preserve">صفحة </w:t></w:r>'
        '${field('PAGE', '1')}'
        '<w:r>$rp<w:t xml:space="preserve"> من </w:t></w:r>'
        '${field('NUMPAGES', '1')}'
        '</w:p></w:ftr>';
  }

  /// Header part that holds the logo: top left of every page.
  String _headerXml(Uint8List png) {
    const off = 342000; // 0.95 cm
    const box = 684000; // 1.9 cm: the logo fits in this square
    final bd = ByteData.sublistView(png);
    final pw = png.length > 24 ? bd.getUint32(16) : 1;
    final ph = png.length > 24 ? bd.getUint32(20) : 1;
    final scale = box / (pw > ph ? pw : ph);
    final cx = (pw * scale).round().clamp(1, box);
    final cy = (ph * scale).round().clamp(1, box);
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:hdr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
        'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<w:p><w:pPr><w:spacing w:before="0" w:after="0"/></w:pPr><w:r><w:drawing>'
        '<wp:anchor distT="0" distB="0" distL="0" distR="0" simplePos="0" relativeHeight="1" behindDoc="0" locked="0" layoutInCell="1" allowOverlap="1">'
        '<wp:simplePos x="0" y="0"/>'
        '<wp:positionH relativeFrom="page"><wp:posOffset>$off</wp:posOffset></wp:positionH>'
        '<wp:positionV relativeFrom="page"><wp:posOffset>$off</wp:posOffset></wp:positionV>'
        '<wp:extent cx="$cx" cy="$cy"/><wp:wrapNone/><wp:docPr id="100" name="Logo"/>'
        '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:pic><pic:nvPicPr><pic:cNvPr id="100" name="logo.png"/><pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="rIdLogo"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>'
        '</a:graphicData></a:graphic></wp:anchor></w:drawing></w:r></w:p></w:hdr>';
  }

  Uint8List build(MutExportDoc doc, MutExportOptions options, {ExamSheet sheet = const ExamSheet()}) {
    final logo = sheet.logo;
    final contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '${logo != null ? '<Default Extension="png" ContentType="image/png"/>' : ''}'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '<Override PartName="/word/footer1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/>'
        '${logo != null ? '<Override PartName="/word/header1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/>' : ''}'
        '</Types>';
    const rels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>';

    final documentRels = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rIdFtr1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer" Target="footer1.xml"/>');
    if (logo != null) {
      documentRels.write('<Relationship Id="rIdHdr1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/header" Target="header1.xml"/>');
    }
    documentRels.write('</Relationships>');

    final files = <String, List<int>>{
      '[Content_Types].xml': utf8.encode(contentTypes),
      '_rels/.rels': utf8.encode(rels),
      'word/document.xml': utf8.encode(_documentXml(doc, options, sheet)),
      'word/_rels/document.xml.rels': utf8.encode(documentRels.toString()),
      'word/footer1.xml': utf8.encode(_footerXml()),
    };
    if (logo != null) {
      files['word/header1.xml'] = utf8.encode(_headerXml(logo));
      files['word/_rels/header1.xml.rels'] = utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rIdLogo" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/logo.png"/>'
        '</Relationships>',
      );
      files['word/media/logo.png'] = logo;
    }
    return zipStored(files);
  }
}
