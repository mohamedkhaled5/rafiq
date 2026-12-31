import 'package:flutter/material.dart';
import 'package:rafiq/features/mutashabihat_export/data/mut_export_options.dart';

/// The choices before an export. Returns null when the user closes it.
Future<MutExportOptions?> showMutExportSheet(
  BuildContext context, {
  required MutExportOptions initial,
  required bool partial,
  required bool hasPairs,
  bool singleGroup = false,
}) {
  return showModalBottomSheet<MutExportOptions>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _MutExportSheet(
      initial: initial,
      partial: partial,
      hasPairs: hasPairs,
      singleGroup: singleGroup,
    ),
  );
}

class _MutExportSheet extends StatefulWidget {
  const _MutExportSheet({
    required this.initial,
    required this.partial,
    required this.hasPairs,
    required this.singleGroup,
  });

  final MutExportOptions initial;
  final bool partial;
  final bool hasPairs;
  final bool singleGroup;

  @override
  State<_MutExportSheet> createState() => _MutExportSheetState();
}

class _MutExportSheetState extends State<_MutExportSheet> {
  late MutExportFormat _format = widget.initial.format;
  late int _limit = widget.initial.limit;
  late bool _pairs = widget.initial.usePairs;
  late MutMarkStyle _markStyle = widget.initial.markStyle;
  late MutAyahStyle _ayahStyle = widget.initial.ayahStyle;
  late double _fontPt = widget.initial.fontPt;
  late bool _groupPerPage = widget.initial.groupPerPage;
  late bool _indexPage = widget.initial.indexPage;

  MutExportOptions get _options => MutExportOptions(
    format: _format,
    limit: _limit,
    usePairs: widget.partial && widget.hasPairs ? _pairs : false,
    markStyle: _markStyle,
    ayahStyle: widget.partial ? _ayahStyle : MutAyahStyle.text,
    fontPt: _fontPt,
    groupPerPage: _groupPerPage,
    indexPage: _indexPage,
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 4),
    child: Text(
      text,
      textDirection: TextDirection.rtl,
      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'تصدير المتشابهات',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.singleGroup)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'هيتصدّر اللي على الكارت اللي اخترته بس.',
                          textDirection: TextDirection.rtl,
                        ),
                      ),
                    _label('الصيغة'),
                    SegmentedButton<MutExportFormat>(
                      segments: const [
                        ButtonSegment(value: MutExportFormat.pdf, label: Text('PDF')),
                        ButtonSegment(value: MutExportFormat.docx, label: Text('Word')),
                        ButtonSegment(value: MutExportFormat.both, label: Text('الاتنين')),
                      ],
                      selected: {_format},
                      onSelectionChanged: (v) => setState(() => _format = v.first),
                    ),
                    if (!widget.singleGroup) ...[
                      _label('عدد النتائج'),
                      DropdownButtonFormField<int>(
                        initialValue: _limit,
                        isExpanded: true,
                        decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                        items: const [
                          DropdownMenuItem(value: 25, child: Text('أول ٢٥')),
                          DropdownMenuItem(value: 50, child: Text('أول ٥٠')),
                          DropdownMenuItem(value: 100, child: Text('أول ١٠٠')),
                          DropdownMenuItem(value: 0, child: Text('كل النتائج (حتى ٣٠٠)')),
                        ],
                        onChanged: (v) => setState(() => _limit = v ?? 50),
                      ),
                    ],
                    if (widget.partial && widget.hasPairs && !widget.singleGroup)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _pairs,
                        onChanged: (v) => setState(() => _pairs = v),
                        title: const Text('أزواج بدل المجموعات', textDirection: TextDirection.rtl),
                        subtitle: const Text(
                          'نفس زرار أزواج / مجموعات في الشاشة.',
                          textDirection: TextDirection.rtl,
                        ),
                      ),
                    _label('تعليم الفروق'),
                    DropdownButtonFormField<MutMarkStyle>(
                      initialValue: _markStyle,
                      isExpanded: true,
                      decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                      items: const [
                        DropdownMenuItem(value: MutMarkStyle.color, child: Text('ألوان زي التطبيق')),
                        DropdownMenuItem(
                          value: MutMarkStyle.colorAndWeight,
                          child: Text('ألوان + عريض وخط تحت (للطباعة أبيض وأسود)'),
                        ),
                      ],
                      onChanged: (v) => setState(() => _markStyle = v ?? MutMarkStyle.color),
                    ),
                    if (widget.partial) ...[
                      _label('شكل الآيات'),
                      DropdownButtonFormField<MutAyahStyle>(
                        initialValue: _ayahStyle,
                        isExpanded: true,
                        decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                        items: const [
                          DropdownMenuItem(value: MutAyahStyle.text, child: Text('نص عادي (مضغوط)')),
                          DropdownMenuItem(value: MutAyahStyle.mushafPage, child: Text('شكل صفحة المصحف')),
                        ],
                        onChanged: _format == MutExportFormat.docx
                            ? null
                            : (v) => setState(() => _ayahStyle = v ?? MutAyahStyle.text),
                      ),
                      if (_format == MutExportFormat.docx)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'شكل صفحة المصحف في PDF بس، والـWord بيفضل نص قابل للتعديل.',
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      if (_ayahStyle == MutAyahStyle.mushafPage)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'كل آية بتتطلع صورة من صفحة المصحف زي ما هي، فحجم الملف بيكبر. مناسب لمجموعة أو اتنين.',
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                    _label('حجم الخط'),
                    DropdownButtonFormField<int>(
                      initialValue: _fontPt.round(),
                      isExpanded: true,
                      decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                      items: const [
                        DropdownMenuItem(value: 16, child: Text('صغير')),
                        DropdownMenuItem(value: 19, child: Text('متوسط')),
                        DropdownMenuItem(value: 22, child: Text('كبير')),
                      ],
                      onChanged: _ayahStyle == MutAyahStyle.mushafPage
                          ? null
                          : (v) => setState(() => _fontPt = (v ?? 19).toDouble()),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _groupPerPage,
                      onChanged: (v) => setState(() => _groupPerPage = v),
                      title: const Text('كل مجموعة في صفحة جديدة', textDirection: TextDirection.rtl),
                      subtitle: const Text('مقفول بيوفّر ورق.', textDirection: TextDirection.rtl),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _indexPage,
                      onChanged: (v) => setState(() => _indexPage = v),
                      title: const Text('صفحة فهرس في الآخر', textDirection: TextDirection.rtl),
                      subtitle: const Text(
                        'كل الآيات اللي في الملف بسورها ورقمها.',
                        textDirection: TextDirection.rtl,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, _options),
              icon: const Icon(Icons.ios_share),
              label: const Text('ابدأ التصدير'),
            ),
          ],
        ),
      ),
    );
  }
}
