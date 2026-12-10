// نافذة في نص الشاشة: إعراب الكلمة، وتجويد الآية، وقراءات الكلمة.
// الإعراب والتجويد من الملفات المنزّلة. القراءات بتتجاب من النت عند الحاجة
// وبتتخزن، ولو مش متاحة بتظهر رسالة هادية من غير ما تبوّظ حاجة.

import 'package:flutter/material.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/downloads/presentation/download_progress.dart';
import 'package:rafiq/features/quran_tools/data/quran_tools_api.dart';
import 'package:rafiq/features/quran_tools/data/quran_tools_store.dart';

class _ToolsData {
  _ToolsData(this.ierab, this.tajweed, this.qiraat, this.qiraatOnline);
  final String? ierab;
  final String? tajweed;
  final String? qiraat;
  final bool qiraatOnline;
}

Future<_ToolsData> _load(int sura, int ayah, int word) async {
  String? ierab;
  String? tajweed;
  String? qiraat;
  var online = true;

  final ierabSura = await QuranToolsStore.readSura(QuranToolsStore.ierab, sura);
  final ierabAyah = ierabSura?[ayah];
  if (ierabAyah != null) {
    final lines = parseIerab(ierabAyah);
    if (word >= 1 && word <= lines.length) ierab = lines[word - 1].text;
  }
  final tajweedSura =
      await QuranToolsStore.readSura(QuranToolsStore.tajweed, sura);
  tajweed = tajweedSura?[ayah];

  var words = await QuranToolsStore.readQiraatAyah(sura, ayah);
  if (words == null) {
    // أول مرة بس بنجيبها من النت، فبنسجلها كتحميل علشان تبان في
    // صفحة التحميلات الحالية لو الشبكة كانت بطيئة.
    final manager = DownloadManager.instance;
    manager.trackExternal(
      id: 'q:$sura:$ayah',
      group: DownloadGroup.qiraat,
      title: 'قراءات الآية $ayah',
      subtitle: 'سورة $sura',
    );
    try {
      words = await QuranToolsApi.instance.fetchQiraatAyah(sura, ayah);
      await QuranToolsStore.writeQiraatAyah(sura, ayah, words);
    } catch (_) {
      online = false;
    } finally {
      manager.finishExternal('q:$sura:$ayah');
    }
  }
  qiraat = words?[word];
  return _ToolsData(ierab, tajweed, qiraat, online);
}

Future<void> showQuranToolsDialog(
  BuildContext context, {
  required int sura,
  required int ayah,
  required int word,
  required String wordText,
}) {
  return showDialog<void>(
    context: context,
    builder: (dctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440, maxHeight: 560),
          child: FutureBuilder<_ToolsData>(
            future: _load(sura, ayah, word),
            builder: (context, snap) {
              final small = Theme.of(context).textTheme.bodySmall;
              final body = <Widget>[];
              if (snap.connectionState != ConnectionState.done) {
                body.add(const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: ProgressRing(value: null, size: 44)),
                ));
              } else {
                final d = snap.data;
                body.add(_section(context, 'إعراب الكلمة',
                    d?.ierab, 'الإعراب لسه بيتنزل، جرب بعد شوية.'));
                body.add(_section(context, 'تجويد الآية',
                    d?.tajweed, 'شرح التجويد لسه بيتنزل، جرب بعد شوية.'));
                final q = d?.qiraat;
                final noDiff = q != null && q.contains('لا خلاف بين القراء') &&
                    !q.contains('@');
                body.add(_section(
                  context,
                  'قراءات الكلمة',
                  noDiff ? 'مفيش خلاف بين القراء في الكلمة دي.' : q,
                  (d?.qiraatOnline ?? false)
                      ? 'مفيش قراءات متاحة للكلمة دي.'
                      : 'القراءات محتاجة نت أول مرة.',
                ));
                body.add(const SizedBox(height: 8));
                body.add(Text(
                  'المحتوى من مركز تفسير للدراسات القرآنية - مصحف سورة.\n'
                  'الإعراب: إعداد الفريق العلمي بمركز تفسير. '
                  'التجويد: أحكام التجويد في كلمات العزيز الحميد - أحمد الطويل. '
                  'القراءات: بيان القراءات على مستوى الكلمة.',
                  style: small,
                  textAlign: TextAlign.center,
                ));
              }
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      wordText,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'الآية $ayah • الكلمة $word',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    ...body,
                    TextButton(
                      onPressed: () => Navigator.of(dctx).pop(),
                      child: const Text('إغلاق'),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}

Widget _section(BuildContext context, String title, String? text, String empty) {
  return Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          (text == null || text.trim().isEmpty) ? empty : text,
          style: const TextStyle(fontSize: 17, height: 1.6),
        ),
      ],
    ),
  );
}

