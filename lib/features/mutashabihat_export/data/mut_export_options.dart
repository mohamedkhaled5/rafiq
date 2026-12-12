import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// The file the user asked for.
enum MutExportFormat { pdf, docx, both }

/// How the differences are marked in the sheet.
enum MutMarkStyle {
  /// The app's own colours only (yellow behind a different word, red behind an
  /// extra one).
  color,

  /// The colours plus a heavier weight and an underline, so a black-and-white
  /// print still shows which words differ (a dotted underline for an extra one).
  colorAndWeight,
}

/// How an ayah is drawn.
enum MutAyahStyle {
  /// The ayah as text, laid out and wrapped by the same engine the app uses.
  text,

  /// The ayah drawn from the printed mushaf page, the way the reader shows it.
  mushafPage,
}

/// Everything the user chooses before an export.
class MutExportOptions {
  const MutExportOptions({
    this.format = MutExportFormat.pdf,
    this.limit = 50,
    this.usePairs = false,
    this.markStyle = MutMarkStyle.color,
    this.ayahStyle = MutAyahStyle.text,
    this.fontPt = 19,
    this.groupPerPage = false,
    this.indexPage = true,
  });

  final MutExportFormat format;

  /// How many results go into the file; 0 means all of them.
  final int limit;

  /// Pairs instead of groups (partial only).
  final bool usePairs;
  final MutMarkStyle markStyle;
  final MutAyahStyle ayahStyle;

  /// Text size of an ayah, in points.
  final double fontPt;

  /// Start every group on a new page.
  final bool groupPerPage;

  /// A last page listing every ayah of the sheet.
  final bool indexPage;

  MutExportOptions copyWith({
    MutExportFormat? format,
    int? limit,
    bool? usePairs,
    MutMarkStyle? markStyle,
    MutAyahStyle? ayahStyle,
    double? fontPt,
    bool? groupPerPage,
    bool? indexPage,
  }) => MutExportOptions(
    format: format ?? this.format,
    limit: limit ?? this.limit,
    usePairs: usePairs ?? this.usePairs,
    markStyle: markStyle ?? this.markStyle,
    ayahStyle: ayahStyle ?? this.ayahStyle,
    fontPt: fontPt ?? this.fontPt,
    groupPerPage: groupPerPage ?? this.groupPerPage,
    indexPage: indexPage ?? this.indexPage,
  );

  Map<String, dynamic> toJson() => {
    'format': format.name,
    'limit': limit,
    'usePairs': usePairs,
    'markStyle': markStyle.name,
    'ayahStyle': ayahStyle.name,
    'fontPt': fontPt,
    'groupPerPage': groupPerPage,
    'indexPage': indexPage,
  };

  /// Reads whatever is there; anything unknown or broken falls back to the
  /// default, so a half-written file never blocks an export.
  factory MutExportOptions.fromJson(Map<String, dynamic> m) {
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) {
      for (final v in values) {
        if (v.name == name) return v;
      }
      return fallback;
    }

    const d = MutExportOptions();
    final pt = m['fontPt'];
    return MutExportOptions(
      format: pick(MutExportFormat.values, m['format'], d.format),
      limit: m['limit'] is int ? m['limit'] as int : d.limit,
      usePairs: m['usePairs'] == true,
      markStyle: pick(MutMarkStyle.values, m['markStyle'], d.markStyle),
      ayahStyle: pick(MutAyahStyle.values, m['ayahStyle'], d.ayahStyle),
      fontPt: pt is num && pt >= 12 && pt <= 28 ? pt.toDouble() : d.fontPt,
      groupPerPage: m['groupPerPage'] == true,
      indexPage: m['indexPage'] != false,
    );
  }
}

/// Remembers the last choices, like the exam sheet settings do.
class MutExportOptionsStore {
  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/mut_export_options.json');
  }

  static Future<MutExportOptions> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return const MutExportOptions();
      final m = jsonDecode(await f.readAsString());
      if (m is Map) return MutExportOptions.fromJson(Map<String, dynamic>.from(m));
      return const MutExportOptions();
    } catch (_) {
      return const MutExportOptions();
    }
  }

  static Future<void> save(MutExportOptions o) async {
    try {
      await (await _file()).writeAsString(jsonEncode(o.toJson()), flush: true);
    } catch (_) {
      // Saving the choices is a convenience; it never blocks an export.
    }
  }
}
