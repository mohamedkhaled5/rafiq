import 'dart:convert';
import 'dart:typed_data';

import 'package:rafiq/features/exams/data/exam_sheet_settings.dart';
import 'package:rafiq/features/exams/export/exam_export_content.dart';
import 'package:rafiq/features/exams/export/exam_sheet_style.dart';

/// Builds a simple editable Word file (.docx): right-to-left paragraphs, one
/// per line of the exam. No packages needed: a .docx is a zip of XML files.
class ExamDocxExporter {
  // Standard Windows Arabic font; Word falls back to its own if it is missing.
  static const _font = 'Traditional Arabic';

  String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  /// size in points, bold flag, centered flag, grey flag
  String _para(String text, {required int pt, bool bold = false, bool center = false, bool grey = false, String? color, int after = 60, bool pageBreak = false, bool keepNext = false}) {
    final half = pt * 2;
    final col = color ?? (grey ? '555555' : null);
    final rpr = '<w:rPr><w:rFonts w:ascii="$_font" w:hAnsi="$_font" w:cs="$_font"/>'
        '${bold ? '<w:b/><w:bCs/>' : ''}'
        '${col != null ? '<w:color w:val="$col"/>' : ''}'
        '<w:sz w:val="$half"/><w:szCs w:val="$half"/><w:rtl/></w:rPr>';
    return '<w:p><w:pPr>${keepNext ? '<w:keepNext/>' : ''}${pageBreak ? '<w:pageBreakBefore/>' : ''}<w:bidi/>'
        '<w:spacing w:after="$after"/>${center ? '<w:jc w:val="center"/>' : ''}</w:pPr>'
        '<w:r>$rpr<w:t xml:space="preserve">${_esc(text)}</w:t></w:r></w:p>';
  }

  /// Name / grade / guardian signature: one row, solid teal borders, empty
  /// cells to write in. Labels run right to left.
  String _formTable() {
    const teal = ExamSheetStyle.tealHex;
    final rp = '<w:rPr><w:rFonts w:ascii="$_font" w:hAnsi="$_font" w:cs="$_font"/>'
        '<w:b/><w:bCs/><w:sz w:val="28"/><w:szCs w:val="28"/><w:rtl/></w:rPr>';
    final cells = StringBuffer();
    for (var i = 0; i < ExamSheetStyle.formLabels.length; i++) {
      cells.write('<w:tc><w:tcPr><w:tcW w:w="${ExamSheetStyle.formWidths[i]}" w:type="dxa"/><w:vAlign w:val="center"/></w:tcPr>'
          '<w:p><w:pPr><w:bidi/><w:spacing w:before="60" w:after="60"/><w:jc w:val="left"/></w:pPr>'
          '<w:r>$rp<w:t xml:space="preserve">${_esc(ExamSheetStyle.formLabels[i])}</w:t></w:r></w:p></w:tc>');
    }
    String edge(String n) => '<w:$n w:val="single" w:sz="8" w:space="0" w:color="$teal"/>';
    return '<w:tbl><w:tblPr><w:bidiVisual/><w:tblW w:w="5000" w:type="pct"/>'
        '<w:tblBorders>${edge('top')}${edge('left')}${edge('bottom')}${edge('right')}${edge('insideV')}</w:tblBorders>'
        '<w:tblLayout w:type="fixed"/>'
        '<w:tblCellMar><w:left w:w="120" w:type="dxa"/><w:right w:w="120" w:type="dxa"/></w:tblCellMar></w:tblPr>'
        '<w:tblGrid>${ExamSheetStyle.formWidths.map((w) => '<w:gridCol w:w="$w"/>').join()}</w:tblGrid>'
        '<w:tr><w:trPr><w:trHeight w:val="680"/></w:trPr>$cells</w:tr></w:tbl>'
        '<w:p><w:pPr><w:spacing w:before="0" w:after="160"/></w:pPr></w:p>';
  }

  String _documentXml(ExamExportContent c, ExamSheet sheet) {
    final b = StringBuffer();
    b.write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><w:body>');
    b.write(_para(c.title, pt: 22, bold: true, center: true, after: 80));
    if (sheet.teacherName.isNotEmpty) {
      b.write(_para(sheet.teacherName, pt: 16, bold: true, center: true, color: ExamSheetStyle.tealHex, after: 80));
    }
    b.write(_para(c.subtitle, pt: 13, center: true, grey: true, after: c.showForm ? 200 : 240));
    if (c.showForm) b.write(_formTable());
    var modelsSeen = 0;
    for (final block in c.blocks) {
      for (var i = 0; i < block.length; i++) {
        final l = block[i];
        // Every line but the last stays with the next one: a question is
        // never split between two pages.
        final keep = i < block.length - 1;
        switch (l.style) {
          case ExportStyle.formTable:
            b.write(_formTable());
          case ExportStyle.modelTitle:
            // Each model after the first starts on a new page.
            b.write(_para(l.text, pt: 20, bold: true, center: true, after: 120, pageBreak: modelsSeen > 0, keepNext: true));
            modelsSeen++;
          case ExportStyle.keyTitle:
            b.write(_para(l.text, pt: 20, bold: true, center: true, after: 160, pageBreak: true, keepNext: true));
          case ExportStyle.label:
            b.write(_para(l.text, pt: 16, bold: true, after: 40, keepNext: keep));
          case ExportStyle.plain:
            b.write(_para(l.text, pt: 15, keepNext: keep));
          case ExportStyle.ayah:
          case ExportStyle.option:
            b.write(_para(l.text, pt: 18, keepNext: keep));
          case ExportStyle.note:
            b.write(_para(l.text, pt: 11, grey: true, keepNext: keep));
          case ExportStyle.title:
          case ExportStyle.subtitle:
            b.write(_para(l.text, pt: 14, keepNext: keep));
          case ExportStyle.mushafAnswer:
            // The Word copy always keeps the answers as text; the band lines
            // only exist in the teacher PDF.
            break;
        }
      }
      b.write(_para('', pt: 8, after: 140));
    }
    final hasLogo = sheet.logo != null;
    b.write('<w:sectPr>${hasLogo ? '<w:headerReference w:type="default" r:id="rIdHdr1"/>' : ''}'
        '<w:pgSz w:w="11906" w:h="16838"/>'
        '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="708" w:footer="708" w:gutter="0"/>'
        '<w:pgBorders w:offsetFrom="page">'
        '${['top', 'left', 'bottom', 'right'].map((s) => '<w:$s w:val="double" w:sz="12" w:space="24" w:color="${ExamSheetStyle.tealHex}"/>').join()}'
        '</w:pgBorders><w:bidi/></w:sectPr></w:body></w:document>');
    return b.toString();
  }

  /// Header part that holds the logo: top left of every page, about 1.9 cm.
  String _headerXml(Uint8List png) {
    const off = 342000; // 0.95 cm
    const box = 684000; // 1.9 cm: the logo fits in this square
    // Width and height are in the PNG header (bytes 16 to 23).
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

  Uint8List build(ExamExportContent content, ExamSheet sheet) {
    final logo = sheet.logo;
    final contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '${logo != null ? '<Default Extension="png" ContentType="image/png"/>' : ''}'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '${logo != null ? '<Override PartName="/word/header1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/>' : ''}'
        '</Types>';
    const rels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>';
    final files = <String, List<int>>{
      '[Content_Types].xml': utf8.encode(contentTypes),
      '_rels/.rels': utf8.encode(rels),
      'word/document.xml': utf8.encode(_documentXml(content, sheet)),
    };
    if (logo != null) {
      files['word/_rels/document.xml.rels'] = utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rIdHdr1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/header" Target="header1.xml"/>'
        '</Relationships>',
      );
      files['word/header1.xml'] = utf8.encode(_headerXml(logo));
      files['word/_rels/header1.xml.rels'] = utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rIdLogo" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/logo.png"/>'
        '</Relationships>',
      );
      files['word/media/logo.png'] = logo;
    }
    return _zipStored(files);
  }

  // ---- minimal zip writer (entries stored without compression) ----

  static final List<int> _crcTable = () {
    final t = List<int>.filled(256, 0);
    for (var n = 0; n < 256; n++) {
      var c = n;
      for (var k = 0; k < 8; k++) {
        c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1);
      }
      t[n] = c;
    }
    return t;
  }();

  static int _crc32(List<int> data) {
    var c = 0xFFFFFFFF;
    for (final b in data) {
      c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
    }
    return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }

  Uint8List _zipStored(Map<String, List<int>> files) {
    final out = BytesBuilder();
    final central = BytesBuilder();
    var offset = 0;
    // Fixed DOS time/date (2026-01-01 00:00): the value does not matter.
    const dosTime = 0;
    const dosDate = ((2026 - 1980) << 9) | (1 << 5) | 1;

    void u16(BytesBuilder b, int v) =>
        b.add([v & 0xFF, (v >> 8) & 0xFF]);
    void u32(BytesBuilder b, int v) =>
        b.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);

    files.forEach((name, data) {
      final nameBytes = utf8.encode(name);
      final crc = _crc32(data);
      // local file header
      u32(out, 0x04034b50);
      u16(out, 20); // version needed
      u16(out, 0x0800); // flags: UTF-8 names
      u16(out, 0); // method: stored
      u16(out, dosTime);
      u16(out, dosDate);
      u32(out, crc);
      u32(out, data.length);
      u32(out, data.length);
      u16(out, nameBytes.length);
      u16(out, 0);
      out.add(nameBytes);
      out.add(data);
      // central directory entry
      u32(central, 0x02014b50);
      u16(central, 20); // version made by
      u16(central, 20); // version needed
      u16(central, 0x0800);
      u16(central, 0);
      u16(central, dosTime);
      u16(central, dosDate);
      u32(central, crc);
      u32(central, data.length);
      u32(central, data.length);
      u16(central, nameBytes.length);
      u16(central, 0); // extra
      u16(central, 0); // comment
      u16(central, 0); // disk
      u16(central, 0); // internal attrs
      u32(central, 0); // external attrs
      u32(central, offset);
      central.add(nameBytes);
      offset += 30 + nameBytes.length + data.length;
    });

    final centralBytes = central.toBytes();
    final centralOffset = offset;
    out.add(centralBytes);
    u32(out, 0x06054b50);
    u16(out, 0);
    u16(out, 0);
    u16(out, files.length);
    u16(out, files.length);
    u32(out, centralBytes.length);
    u32(out, centralOffset);
    u16(out, 0);
    return out.toBytes();
  }
}
