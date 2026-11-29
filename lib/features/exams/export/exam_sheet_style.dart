/// Look of the exported exam sheet (PDF and Word). The teacher name and the logo
/// are the user's choice (see ExamSheetSettings).
class ExamSheetStyle {
  /// Teal used for the page border, the table and the teacher name.
  static const tealHex = '1F6F6B';
  static const tealArgb = 0xFF1F6F6B;

  /// Labels of the fill-in table, from right to left (Arabic reading order).
  static const formLabels = ['اسم الطالب/ة :-', 'الدرجة :-', 'توقيع ولي الأمر :-'];

  /// Relative widths of the three cells (same order as [formLabels]).
  static const formWidths = [3500, 2300, 3600];
}
