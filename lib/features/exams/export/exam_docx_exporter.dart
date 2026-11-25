import 'dart:convert';
import 'dart:typed_data';

import 'package:rafiq/features/exams/export/exam_export_content.dart';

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
  String _para(String text, {required int pt, bool bold = false, bool center = false, bool grey = false, int after = 60, bool pageBreak = false}) {
    final half = pt * 2;
    final rpr = '<w:rPr><w:rFonts w:ascii="$_font" w:hAnsi="$_font" w:cs="$_font"/>'
        '${bold ? '<w:b/><w:bCs/>' : ''}'
        '${grey ? '<w:color w:val="555555"/>' : ''}'
        '<w:sz w:val="$half"/><w:szCs w:val="$half"/><w:rtl/></w:rPr>';
    return '<w:p><w:pPr>${pageBreak ? '<w:pageBreakBefore/>' : ''}<w:bidi/>${center ? '<w:jc w:val="center"/>' : ''}'
        '<w:spacing w:after="$after"/></w:pPr>'
        '<w:r>$rpr<w:t xml:space="preserve">${_esc(text)}</w:t></w:r></w:p>';
  }

  String _documentXml(ExamExportContent c) {
    final b = StringBuffer();
    b.write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>');
    b.write(_para(c.title, pt: 22, bold: true, center: true, after: 80));
    b.write(_para(c.subtitle, pt: 13, center: true, grey: true, after: 240));
    var modelsSeen = 0;
    for (final block in c.blocks) {
      for (final l in block) {
        switch (l.style) {
          case ExportStyle.modelTitle:
            // Each model after the first starts on a new page.
            b.write(_para(l.text, pt: 20, bold: true, center: true, after: 120, pageBreak: modelsSeen > 0));
            modelsSeen++;
          case ExportStyle.label:
            b.write(_para(l.text, pt: 16, bold: true, after: 40));
          case ExportStyle.plain:
            b.write(_para(l.text, pt: 15));
          case ExportStyle.ayah:
          case ExportStyle.option:
            b.write(_para(l.text, pt: 18));
          case ExportStyle.note:
            b.write(_para(l.text, pt: 11, grey: true));
          case ExportStyle.title:
          case ExportStyle.subtitle:
            b.write(_para(l.text, pt: 14));
        }
      }
      b.write(_para('', pt: 8, after: 160));
    }
    b.write('<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
        '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="708" w:footer="708" w:gutter="0"/>'
        '<w:bidi/></w:sectPr></w:body></w:document>');
    return b.toString();
  }

  Uint8List build(ExamExportContent content) {
    const contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '</Types>';
    const rels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>';
    return _zipStored({
      '[Content_Types].xml': utf8.encode(contentTypes),
      '_rels/.rels': utf8.encode(rels),
      'word/document.xml': utf8.encode(_documentXml(content)),
    });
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
