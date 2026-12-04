// مشاركة آية (أو كذا آية ورا بعض) كنص أو كصورة. نص الآية بيتاخد من الآيات
// المحفوظة في التطبيق زي ما هو بالظبط، ومفيش أي حاجة بتتولّد أو بتتغيّر.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';
import 'package:share_plus/share_plus.dart';

/// يفتح ورقة المشاركة للآية رقمها العالمي [global].
Future<void> showShareAyahSheet(BuildContext context, int global) async {
  final quran = await OfflineQuranData.load();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => Directionality(
      textDirection: TextDirection.rtl,
      child: _ShareAyahSheet(quran: quran, startGlobal: global),
    ),
  );
}

class _CardStyle {
  const _CardStyle(this.name, this.background, this.textColor, this.subColor);
  final String name;
  final Color background, textColor, subColor;
}

class _ShareAyahSheet extends StatefulWidget {
  const _ShareAyahSheet({required this.quran, required this.startGlobal});
  final OfflineQuranData quran;
  final int startGlobal;

  @override
  State<_ShareAyahSheet> createState() => _ShareAyahSheetState();
}

class _ShareAyahSheetState extends State<_ShareAyahSheet> {
  static const _styles = [
    _CardStyle('فاتح', Color(0xFFFFFFFF), Color(0xFF1B1B1B), Color(0xFF5F6B66)),
    _CardStyle(
      'كريمي',
      Color(0xFFF7F0DC),
      Color(0xFF2B2418),
      Color(0xFF7A6A45),
    ),
    _CardStyle('أخضر', Color(0xFF0F5A43), Color(0xFFFFFFFF), Color(0xFFBFE3D3)),
    _CardStyle('داكن', Color(0xFF16201C), Color(0xFFF1F1EA), Color(0xFF9FB3AA)),
  ];

  final _boundaryKey = GlobalKey();
  int _count = 1;
  int _style = 1;
  bool _withRef = true;
  bool _busy = false;
  String? _error;

  QuranAyah get _first => widget.quran.ayahs[widget.startGlobal - 1];

  /// الآيات المختارة: من الآية اللي اتحددت، ورا بعض، جوه نفس السورة.
  List<QuranAyah> get _ayahs {
    final out = <QuranAyah>[];
    for (
      var g = widget.startGlobal;
      g < widget.startGlobal + _count && g <= 6236;
      g++
    ) {
      final a = widget.quran.ayahs[g - 1];
      if (a.surahNumber != _first.surahNumber) break;
      out.add(a);
    }
    return out;
  }

  int get _maxCount {
    var n = 0;
    for (var g = widget.startGlobal; g <= 6236 && n < 10; g++) {
      if (widget.quran.ayahs[g - 1].surahNumber != _first.surahNumber) break;
      n++;
    }
    return n;
  }

  String get _body => '﴿ ${_ayahs.map((a) => a.text).join(' ')} ﴾';

  String get _reference {
    final list = _ayahs;
    final a = list.first;
    final z = list.last;
    return list.length == 1
        ? 'سورة ${a.surahName} • الآية ${a.numberInSurah}'
        : 'سورة ${a.surahName} • الآيات ${a.numberInSurah} - ${z.numberInSurah}';
  }

  Future<void> _shareText() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final text = _withRef ? '$_body\n\n$_reference' : _body;
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذرت المشاركة: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareImage() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final boundary =
          _boundaryKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) throw StateError('المعاينة مش جاهزة');
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('تعذر إنشاء الصورة');
      final dir = await getTemporaryDirectory();
      final a = _first;
      final file = File(
        '${dir.path}/ayah_${a.surahNumber}_${a.numberInSurah}_$_count.png',
      );
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path, mimeType: 'image/png')]),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذرت مشاركة الصورة: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _preview() {
    final st = _styles[_style];
    final len = _body.length;
    final size = len > 400 ? 20.0 : (len > 200 ? 24.0 : 28.0);
    return Center(
      child: RepaintBoundary(
        key: _boundaryKey,
        child: Container(
          width: 360,
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
          decoration: BoxDecoration(color: st.background),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _body,
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontSize: size,
                  height: 2.0,
                  color: st.textColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (_withRef) ...[
                const SizedBox(height: 18),
                Text(
                  _reference,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(fontSize: 15, color: st.subColor),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final max = _maxCount;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('مشاركة الآية', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            _preview(),
            const SizedBox(height: 16),
            if (max > 1)
              DropdownButtonFormField<int>(
                initialValue: _count,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'عدد الآيات (من الآية المحددة)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  for (var i = 1; i <= max; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text(i == 1 ? 'آية واحدة' : '$i آيات'),
                    ),
                ],
                onChanged: (v) => setState(() => _count = v ?? 1),
              ),
            const SizedBox(height: 8),
            Text('لون الصورة', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                for (var i = 0; i < _styles.length; i++)
                  ButtonSegment(value: i, label: Text(_styles[i].name)),
              ],
              selected: {_style},
              onSelectionChanged: (s) => setState(() => _style = s.first),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('اكتب اسم السورة ورقم الآية'),
              value: _withRef,
              onChanged: (v) => setState(() => _withRef = v),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _shareImage,
                    icon: const Icon(Icons.image_outlined),
                    label: const Text('شارك كصورة'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _shareText,
                    icon: const Icon(Icons.text_snippet_outlined),
                    label: const Text('شارك كنص'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
