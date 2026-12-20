import 'dart:async';

import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qvp_flutter/qvp_flutter.dart';
import 'package:rafiq/core/providers/core_providers.dart';
import 'package:rafiq/features/search/presentation/mushaf_search_screen.dart';
import 'package:rafiq/features/mutashabihat/presentation/mutashabihat_screen.dart';
import 'package:rafiq/features/similar_ayat/presentation/similar_ayat_screen.dart';
import 'package:rafiq/features/sources/presentation/sources_screen.dart';
import 'package:rafiq/features/share_ayah/presentation/share_ayah_sheet.dart';
import 'package:rafiq/features/word_meanings/data/word_meanings_repository.dart';
import 'package:rafiq/features/quran_tools/presentation/quran_tools_dialog.dart';
import 'package:rafiq/features/audio/presentation/quran_mini_player.dart';
import 'package:rafiq/features/mushaf/presentation/ayah_card_sheet.dart';

import 'package:rafiq/features/mushaf/data/last_read_store.dart';
import 'package:rafiq/features/wird/data/wird_hooks.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';
import 'package:rafiq/features/wird/presentation/wird_mark.dart';
import 'package:rafiq/features/mushaf/domain/page_navigation.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/downloads/presentation/download_progress.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/quran/domain/repositories/quran_repository.dart';

class MushafReaderScreen extends ConsumerStatefulWidget {
  const MushafReaderScreen({
    super.key,
    this.initialPage = 1,
    this.resumeLast = false,
    this.initialSurahNumber,
  });

  final int initialPage;

  /// لما تبقى true (الشاشة الرئيسية بس) بيفتح على آخر صفحة كنت واقف عندها.
  final bool resumeLast;
  final int? initialSurahNumber;

  @override
  ConsumerState<MushafReaderScreen> createState() => _MushafReaderScreenState();
}

class _MushafReaderScreenState extends ConsumerState<MushafReaderScreen> {
  /// الشريط السفلي ظاهر أول ما تفتح، والضغطة على الشاشة تخفيه وتظهره.
  bool _barVisible = true;

  /// لوحة القارئ (المشغّل). بتتخبّى بـ Offstage علشان الصوت يفضل شغال.
  bool _playerOpen = false;

  QvpEngine? _engine;
  QvpAtlas? _atlas;
  QvpPage? _page;

  final QvpViewController _viewController = QvpViewController();

  final GlobalKey<QuranMiniPlayerState> _audioPlayerKey =
      GlobalKey<QuranMiniPlayerState>();

  int? _pendingAudioPage;
  int? _audioSurah;
  int? _audioAyah;
  int _currentPage = 1;
  int _loadRequest = 0;

  bool _loading = true;
  String? _error;
  String? _selectedText;
  Future<WordMeanings>? _meaningsFuture;
  QvpWordInfo? _selectedWord;
  String? _selectedKey;
  bool _wirdHere = false;
  int? _selSurah;
  int? _selAyah;
  Map<int, String> _surahNames = const {};
  bool _bookmarkBusy = false;
  String? _pendingSearchKey;
  int _pendingSearchLen = 1;
  int? _pendingSearchPage;
  Offset? _swipeStart;
  int? _swipePointer;

  @override
  void initState() {
    super.initState();
    _currentPage = MushafPageNavigation.validate(widget.initialPage);
    _initialize();
    WirdHooks.init();
    WirdStore.changes.addListener(_refreshWird);
    OfflineQuranData.load()
        .then((d) {
          if (mounted) {
            setState(
              () => _surahNames = {for (final s in d.surahs) s.number: s.name},
            );
          }
        })
        .catchError((_) {});
  }

  String _surahLabel(int n) {
    final name = _surahNames[n];
    return name == null ? '$n' : '$n ($name)';
  }

  Future<void> _initialize() async {
    try {
      final database = ref.read(databaseProvider);
      await database.ensureMushafStorage();

      final engine = QvpEngine.open();

      if (!mounted) {
        engine.dispose();
        return;
      }

      _engine = engine;

      // The atlas maps surah/ayah identifiers to the exact QVP page set.
      final atlasData = await rootBundle.load('assets/mushaf/pages/atlas.qva');
      final atlasBytes = atlasData.buffer.asUint8List(
        atlasData.offsetInBytes,
        atlasData.lengthInBytes,
      );
      _atlas = engine.loadAtlas(atlasBytes);

      // Open the first Mushaf page for the selected surah, when provided.
      final surahNumber = widget.initialSurahNumber;
      if (surahNumber != null) {
        if (surahNumber < 1 || surahNumber > 114) {
          throw ArgumentError.value(surahNumber, 'initialSurahNumber');
        }
        final surahPage = _atlas!.pageOfSurah(surahNumber);
        if (surahPage == null) {
          throw StateError('لم يتم العثور على صفحة بداية السورة $surahNumber');
        }
        _currentPage = MushafPageNavigation.validate(surahPage);
      }

      int? resumedFrom;
      if (widget.resumeLast && surahNumber == null) {
        final saved = await LastReadStore.load();
        if (saved != null && saved != _currentPage) {
          _currentPage = MushafPageNavigation.validate(saved);
          resumedFrom = _currentPage;
        }
      }

      await _loadPage(_currentPage);
      if (resumedFrom != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('كمّلت من آخر صفحة وقفت عندها: $resumedFrom')),
        );
      }
    } catch (error, stack) {
      debugPrint('Mushaf initialization failed: $error\n$stack');
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  String _pageFileName(int page) => page.toString().padLeft(3, '0');

  Future<void> _loadPage(int target) async {
    if (target < 1 || target > MushafPageNavigation.totalPages) return;

    final engine = _engine;
    if (engine == null) return;

    final request = ++_loadRequest;

    setState(() {
      _loading = true;
      _error = null;
      _selectedWord = null;
      _selectedText = null;
      _selectedKey = null;
      _selSurah = null;
      _selAyah = null;
    });

    QvpPage? newPage;

    try {
      final fileName = _pageFileName(target);
      final pageData = await rootBundle.load(
        'assets/mushaf/pages/$fileName.qvp',
      );

      if (!mounted || request != _loadRequest) return;

      final bytes = pageData.buffer.asUint8List(
        pageData.offsetInBytes,
        pageData.lengthInBytes,
      );

      newPage = engine.loadPage(bytes);

      try {
        final wordsJson = await rootBundle.loadString(
          'assets/mushaf/pages/$fileName.words.json',
        );

        if (!mounted || request != _loadRequest) {
          newPage.dispose();
          return;
        }

        newPage.attachWords(wordsJson);
      } catch (error) {
        debugPrint('Words sidecar unavailable for page $target: $error');
      }

      if (!mounted || request != _loadRequest) {
        newPage.dispose();
        return;
      }

      final oldPage = _page;

      setState(() {
        _page = newPage;
        _currentPage = target;
        _loading = false;
        _error = null;
      });
      LastReadStore.save(target);
      _refreshWird();

      newPage = null;

      // التظليل بيتحط بعد أول فريم للصفحة الجديدة، مش هنا على طول: الباكدج بيبدأ
      // الباند شفاف وبيوصّل لونه مع ساعة الصفحة، والساعة دي الـ view هو اللي بيحرّكها.
      // لو حطينا التظليل قبل ما الـ view يتولد مفيش حاجة تحرّك الساعة، فالباند يفضل
      // شفاف والكلمة تبان من غير لون (وده اللي كان بيحصل في أول انتقال).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _loading || _page == null || _page!.isDisposed) return;
        if (_currentPage != target) return;
        // فيه انتقال لصفحة نتيجة تانية لسه مستني: التلوين يروح معاها.
        if (_pendingSearchPage != null && _pendingSearchPage != target) return;
        _applyAudioHighlight(target);
        _applyPendingSearchHighlight();
      });

      // Persist the reading position locally; failures must not block reading.
      try {
        await ref.read(databaseProvider).saveMushafReadingPosition(target);
      } catch (storageError) {
        debugPrint('Could not save Mushaf reading position: $storageError');
      }

      if (oldPage != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          oldPage.dispose();
        });
      }

      // The audio moved to another page while this page was loading.
      final pendingAudioPage = _pendingAudioPage;
      _pendingAudioPage = null;
      if (pendingAudioPage != null &&
          pendingAudioPage != _currentPage &&
          mounted) {
        _goToPage(pendingAudioPage);
      }

      // A search result came in while a page was still loading.
      final pendingSearchPage = _pendingSearchPage;
      _pendingSearchPage = null;
      if (pendingSearchPage != null &&
          pendingSearchPage != _currentPage &&
          mounted) {
        _goToPage(pendingSearchPage);
      }
    } catch (error, stack) {
      debugPrint('Failed to load mushaf page $target: $error\n$stack');
      newPage?.dispose();

      if (mounted && request == _loadRequest) {
        setState(() {
          _loading = false;
          _error = 'تعذر تحميل الصفحة $target\n$error';
        });
      }
    }
  }

  void _selectWord(QvpWordInfo word) {
    setState(() {
      _selectedWord = word;
      _meaningsFuture = WordMeaningsRepository.lookup(
        word.surah,
        word.ayah,
        int.tryParse('${word.word}') ?? 0,
      );
      _selectedText = word.text;
      _selSurah = word.surah;
      _selAyah = word.ayah;
      _selectedKey =
          'السورة ${_surahLabel(word.surah)} • الآية ${word.ayah} • الكلمة ${word.word}';
    });
    _audioPlayerKey.currentState?.selectAyahIfIdle(
      _globalAyahFromKey(word.surah, word.ayah),
    );
    _showSelectionDialog();
    debugPrint('Selected Quran word: ${word.wordKey} | ${word.text}');
  }

  void _selectDecoration(QvpDecorationInfo decoration) {
    if (decoration.surah <= 0 || decoration.ayah <= 0) return;

    setState(() {
      _selectedWord = null;
      _selectedText = null;
      _selSurah = decoration.surah;
      _selAyah = decoration.ayah;
      _selectedKey =
          'السورة ${_surahLabel(decoration.surah)} • الآية ${decoration.ayah}';
    });
    _audioPlayerKey.currentState?.selectAyahIfIdle(
      _globalAyahFromKey(decoration.surah, decoration.ayah),
    );
    _showSelectionDialog();
  }

  void _goToPage(int page) {
    if (page < 1 || page > MushafPageNavigation.totalPages) return;
    if (page == _currentPage || _loading) return;

    _viewController.reset();
    _loadPage(page);
  }

  /// Word indexes on the current page for a search match of [len] words
  /// starting at [parts] (surah, ayah, word). Words not on this page are skipped.
  List<int> _searchWordIndexes(List<int> parts, int len) {
    final page = _page;
    if (page == null) return const [];
    final result = <int>[];
    for (var i = 0; i < len; i++) {
      final index = page.findWord(parts[0], parts[1], parts[2] + i);
      if (index >= 0) result.add(index);
    }
    return result;
  }

  static const QvpHighlightStyle _searchHighlightStyle = QvpHighlightStyle(
    mode: 'both',
    ink: 0x17251DFF,
    band: 0xFFFFD54FFF,
    ms: 180,
  );

  static const QvpHighlightStyle _audioHighlightStyle = QvpHighlightStyle(
    mode: 'band',
    band: 0xFFFFD76AFF,
    ms: 160,
    padX: 0.10,
    padY: 0.04,
  );

  /// يلوّن الكلمات اللي جاية من البحث أو المتشابهات على الصفحة المعروضة.
  void _applyPendingSearchHighlight() {
    final qvp = _page;
    if (qvp == null || qvp.isDisposed) return;
    final pendingKey = _pendingSearchKey;
    if (pendingKey == null) return;
    _pendingSearchKey = null;
    final parts = pendingKey.split(':').map(int.parse).toList();
    final wordIdx = _searchWordIndexes(parts, _pendingSearchLen);
    if (wordIdx.isEmpty) return;
    qvp.highlight(T.words(wordIdx), _searchHighlightStyle);
  }

  /// يلوّن آية الصوت لو الصفحة دي هي صفحتها.
  void _applyAudioHighlight(int page) {
    final qvp = _page;
    if (qvp == null || qvp.isDisposed) return;
    final surah = _audioSurah;
    final ayah = _audioAyah;
    if (surah == null || ayah == null) return;
    if (_atlas?.pageOf(surah, ayah) != page) return;
    qvp.highlight('$surah:$ayah', _audioHighlightStyle);
  }

  Future<void> _openSearch() async {
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => const MushafSearchScreen()),
    );
    if (!mounted || result == null) return;
    if (result['key'] == null) {
      // جاي من بحث التفسير والمعاني: نفتح الصفحة بس.
      _goToPage(result['page'] as int);
      return;
    }
    _applySearchResult(result);
  }

  Future<void> _openMutashabihat() async {
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => const MutashabihatScreen()),
    );
    if (!mounted || result == null) return;
    _applySearchResult(result);
  }

  Future<void> _openSimilarAyat() async {
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => const SimilarAyatScreen()),
    );
    if (!mounted || result == null) return;
    _applySearchResult(result);
  }

  /// Opens the page of a result (from search, repeated phrases or partial
  /// mutashabihat) and highlights the matched words.
  void _applySearchResult(Map<String, dynamic> result) {
    final page = result['page'] as int;
    _pendingSearchKey = result['key'] as String;
    _pendingSearchLen = (result['len'] as int?) ?? 1;
    _pendingSearchPage = page;
    if (page == _currentPage && _page != null && !_loading) {
      // الصفحة معروضة خلاص: التلوين على طول.
      _pendingSearchPage = null;
      _applyPendingSearchHighlight();
    } else if (!_loading) {
      // صفحة تانية: نروحلها، والتلوين بيحصل بعد ما تترسم.
      _goToPage(page);
    }
    // لو فيه صفحة لسه بتتحمّل، الهدف بيفضل مستني لحد ما تحميلها يخلص.
  }

  static const List<int> _surahAyahCounts = [
    7,
    286,
    200,
    176,
    120,
    165,
    206,
    75,
    129,
    109,
    123,
    111,
    43,
    52,
    99,
    128,
    111,
    110,
    98,
    135,
    112,
    78,
    118,
    64,
    77,
    227,
    93,
    88,
    69,
    60,
    34,
    30,
    73,
    54,
    45,
    83,
    182,
    88,
    75,
    85,
    54,
    53,
    89,
    59,
    37,
    35,
    38,
    29,
    18,
    45,
    60,
    49,
    62,
    55,
    78,
    96,
    29,
    22,
    24,
    13,
    14,
    11,
    11,
    18,
    12,
    12,
    30,
    52,
    52,
    44,
    28,
    28,
    20,
    56,
    40,
    31,
    50,
    40,
    46,
    42,
    29,
    19,
    36,
    25,
    22,
    17,
    19,
    26,
    30,
    20,
    15,
    21,
    11,
    8,
    8,
    19,
    5,
    8,
    8,
    11,
    11,
    8,
    3,
    9,
    5,
    4,
    7,
    3,
    6,
    3,
    5,
    4,
    5,
    6,
  ];

  int _globalAyahFromKey(int surah, int ayah) {
    var total = 0;
    for (var i = 0; i < surah - 1; i++) {
      total += _surahAyahCounts[i];
    }
    return total + ayah;
  }

  (int, int) _surahAyahFromGlobal(int global) {
    var remaining = global;
    for (var i = 0; i < _surahAyahCounts.length; i++) {
      if (remaining <= _surahAyahCounts[i]) return (i + 1, remaining);
      remaining -= _surahAyahCounts[i];
    }
    return (114, 6);
  }

  void _onAudioAyahChanged(int global) {
    final (surah, ayah) = _surahAyahFromGlobal(global);
    _audioSurah = surah;
    _audioAyah = ayah;
    final target = _atlas?.pageOf(surah, ayah);
    if (target != null && target != _currentPage) {
      if (_loading) {
        _pendingAudioPage = target;
      } else {
        _goToPage(target);
      }
    } else if (_page != null) {
      _page!.clearHighlights();
      _page!.highlight('$surah:$ayah', _audioHighlightStyle);
    }
  }

  Future<void> _saveCurrentBookmark() async {
    if (_bookmarkBusy || _page == null) return;
    setState(() => _bookmarkBusy = true);
    try {
      final word = _selectedWord;
      await ref
          .read(databaseProvider)
          .saveMushafBookmark(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            page: _currentPage,
            surah: word?.surah ?? 0,
            ayah: word?.ayah ?? 0,
            word: word?.word ?? 0,
            wordText: word?.text ?? 'الصفحة $_currentPage',
            title: word == null
                ? 'الصفحة $_currentPage'
                : 'السورة ${word.surah} - الآية ${word.ayah} - الكلمة ${word.word}',
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            word == null
                ? 'تم حفظ الصفحة $_currentPage'
                : 'تم حفظ موضع الكلمة المحددة',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تعذر حفظ العلامة: $error')));
    } finally {
      if (mounted) setState(() => _bookmarkBusy = false);
    }
  }

  Future<void> _showBookmarks() async {
    if (_bookmarkBusy) return;
    setState(() => _bookmarkBusy = true);
    try {
      var bookmarks = await ref.read(databaseProvider).getMushafBookmarks();
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) => StatefulBuilder(
          builder: (sheetContext, setSheetState) => SafeArea(
            child: SizedBox(
              height: MediaQuery.of(sheetContext).size.height * 0.7,
              child: bookmarks.isEmpty
                  ? const Center(child: Text('لا توجد علامات مرجعية بعد'))
                  : ListView.separated(
                      itemCount: bookmarks.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = bookmarks[index];
                        final id = item['id']! as String;
                        final page = item['page']! as int;
                        final surah = item['surah']! as int;
                        final ayah = item['ayah']! as int;
                        final wordText = item['wordText']! as String;
                        final title = item['title']! as String;
                        final location = surah > 0 && ayah > 0
                            ? 'السورة $surah • الآية $ayah • الصفحة $page'
                            : 'الصفحة $page';
                        final displayName = title.isNotEmpty ? title : wordText;

                        return ListTile(
                          leading: const Icon(Icons.bookmark),
                          title: Text(
                            displayName,
                            textDirection: TextDirection.rtl,
                          ),
                          subtitle: Text(location),
                          onTap: () {
                            Navigator.pop(sheetContext);
                            _goToPage(page);
                          },
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'تعديل اسم العلامة',
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () async {
                                  final controller = TextEditingController(
                                    text: displayName,
                                  );
                                  final newName = await showDialog<String>(
                                    context: sheetContext,
                                    builder: (dialogContext) => AlertDialog(
                                      title: const Text('تعديل اسم العلامة'),
                                      content: TextField(
                                        controller: controller,
                                        autofocus: true,
                                        textDirection: TextDirection.rtl,
                                        decoration: const InputDecoration(
                                          labelText: 'اسم العلامة',
                                          hintText: 'اكتب اسمًا واضحًا',
                                        ),
                                        onSubmitted: (value) =>
                                            Navigator.pop(dialogContext, value),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(dialogContext),
                                          child: const Text('إلغاء'),
                                        ),
                                        FilledButton(
                                          onPressed: () => Navigator.pop(
                                            dialogContext,
                                            controller.text,
                                          ),
                                          child: const Text('حفظ'),
                                        ),
                                      ],
                                    ),
                                  );

                                  final trimmedName = newName?.trim();
                                  if (trimmedName == null ||
                                      trimmedName.isEmpty) {
                                    return;
                                  }

                                  try {
                                    await ref
                                        .read(databaseProvider)
                                        .renameMushafBookmark(
                                          id: id,
                                          title: trimmedName,
                                        );
                                    bookmarks = await ref
                                        .read(databaseProvider)
                                        .getMushafBookmarks();
                                    setSheetState(() {});
                                  } catch (error) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'تعذر تعديل اسم العلامة: $error',
                                          ),
                                        ),
                                      );
                                    }
                                  }
                                },
                              ),
                              IconButton(
                                tooltip: 'حذف العلامة',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () async {
                                  await ref
                                      .read(databaseProvider)
                                      .deleteMushafBookmark(id);
                                  bookmarks = await ref
                                      .read(databaseProvider)
                                      .getMushafBookmarks();
                                  setSheetState(() {});
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'تم حذف العلامة المرجعية',
                                        ),
                                      ),
                                    );
                                  }
                                },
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
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('تعذر تحميل العلامات: $error')));
      }
    } finally {
      if (mounted) setState(() => _bookmarkBusy = false);
    }
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    WirdStore.changes.removeListener(_refreshWird);
    _loadRequest++;
    _page?.dispose();
    _atlas?.dispose();
    _engine?.dispose();
    _viewController.dispose();
    super.dispose();
  }

  /// يقفل الشريط الجانبي وبعدين ينفّذ الأمر (null يعني الزرار معطّل).
  Widget _menuTile(
    IconData icon,
    String title,
    VoidCallback? action, {
    String? trailing,
  }) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: trailing == null
          ? null
          : Text(
              trailing,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Color(0xFFB26A00),
              ),
            ),
      enabled: action != null,
      onTap: action == null
          ? null
          : () {
              Navigator.of(context).pop();
              action();
            },
    );
  }

  /// بطاقة مميزة لأساس التطبيق (المتشابهات والاختبارات).
  Widget _featuredCard(IconData icon, String title, String subtitle, VoidCallback action) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Material(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            Navigator.of(context).pop();
            action();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: scheme.onPrimary.withValues(alpha: 0.18),
                  child: Icon(icon, color: scheme.onPrimary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: scheme.onPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: scheme.onPrimary.withValues(alpha: 0.85),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_left, color: scheme.onPrimary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _menuSection(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
    child: Text(title, style: Theme.of(context).textTheme.labelLarge),
  );

  Widget _buildSideMenu() {
    final nav = Navigator.of(context);
    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'رفيق',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
            ),
            const Divider(),
            _featuredCard(
              Icons.compare_arrows,
              'المتشابهات',
              'عبارات مكررة 100% في القرآن',
              _openMutashabihat,
            ),
            _featuredCard(
              Icons.join_inner,
              'المتشابهات الجزئية',
              'تشابه أقل من 100% بين الآيات',
              _openSimilarAyat,
            ),
            _featuredCard(
              Icons.quiz_outlined,
              'اختبارات القرآن',
              'اختبر نفسك وصدّر الورقة',
              () => nav.pushNamed('/exams'),
            ),
            _menuSection('اسمع'),
            _menuTile(
              Icons.headphones_outlined,
              'تلاوة السور كاملة',
              () => nav.pushNamed('/surah-player'),
            ),
            _menuTile(
              Icons.download_for_offline_outlined,
              'التحميلات (تفاسير وتلاوات بدون نت)',
              () => nav.pushNamed('/downloads'),
            ),
            AnimatedBuilder(
              animation: DownloadManager.instance,
              builder: (context, _) {
                final active = DownloadManager.instance.activeCount;
                return _menuTile(
                  Icons.downloading,
                  active > 0
                      ? 'التحميلات الحالية ($active)'
                      : 'التحميلات الحالية',
                  () => nav.pushNamed('/current-downloads'),
                );
              },
            ),
            _menuSection('احفظ وراجع'),
            _menuTile(
              Icons.psychology_outlined,
              'وضع الحفظ (إخفاء وتسميع وتكرار)',
              null,
              trailing: 'قريبا',
            ),
            _menuTile(
              Icons.event_available_outlined,
              'ورد القراءة والختمة',
              null,
              trailing: 'قريبا',
            ),
            _menuSection('أدوات الصفحة'),
            _menuTile(
              Icons.bookmarks_outlined,
              'علاماتي المرجعية',
              _bookmarkBusy ? null : _showBookmarks,
            ),
            _menuTile(
              Icons.bookmark_add_outlined,
              'حفظ الصفحة أو موضع الكلمة',
              _page == null || _bookmarkBusy ? null : _saveCurrentBookmark,
            ),
            _menuTile(
              Icons.help_outline,
              'اعرض شرح الصفحات تاني',
              () async {
                await HelpSeenStore.reset();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('تمام. الشرح هيظهر تاني أول مرة تفتح كل صفحة.'),
                  ),
                );
              },
            ),
            _menuSection('عن التطبيق'),
            _menuTile(
              Icons.info_outline,
              'المصادر',
              () => nav.push(
                MaterialPageRoute<void>(builder: (_) => const SourcesScreen()),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// مفتاح لكل صفحة علشان نقدر نمسح تظليل الكلمة بعد قفل البطاقة.
  final Map<int, GlobalKey<QvpPageViewState>> _viewKeys = {};

  // ضغط مطوّل بنقيسه إحنا (٤٢٠ ملي ثانية) علشان البطاقة تفتح والإصبع لسه نازل،
  // من غير ما نستنى الباكدج لحد ما ترفع إيدك.
  Timer? _holdTimer;
  Offset? _holdStart;
  bool _holdOpened = false;
  bool _cardOpen = false;

  void _cancelHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
  }

  void _startHold(Offset position) {
    _cancelHold();
    _holdStart = position;
    _holdTimer = Timer(const Duration(milliseconds: 420), () {
      final start = _holdStart;
      final page = _page;
      if (!mounted || start == null || page == null || _loading || _cardOpen) {
        return;
      }
      try {
        final v = _viewController.toView(start);
        final h = page.hitTestView(v.dx, v.dy, const QvpHitOptions(maxDistance: 24));
        if (h == null || h.word < 0) return;
        _holdOpened = true;
        HapticFeedback.selectionClick();
        _openCardFor(page.words[h.word]);
      } catch (e) {
        debugPrint('hold hit test failed: $e');
      }
    });
  }

  /// احتياطي: لو التوقيت بتاعنا ما اشتغلش، الباكدج بيبلّغ لما ترفع إيدك.
  void _onLongSelect(List<int> indexes) {
    final page = _page;
    if (_holdOpened || indexes.isEmpty || page == null) return;
    final sorted = [...indexes]..sort();
    _openCardFor(page.words[sorted.first]);
  }

  Future<void> _openCardFor(QvpWordInfo w) async {
    if (_cardOpen) return;
    _cardOpen = true;
    final word = int.tryParse('${w.word}') ?? 1;
    final global = _globalAyahFromKey(w.surah, w.ayah);
    _audioPlayerKey.currentState?.selectAyahIfIdle(global);
    final shownPage = _currentPage;
    try {
      await showAyahCard(
        context,
        global: global,
        word: word,
        wirdHere: _wirdHere,
        onAyahChanged: (g) => _audioPlayerKey.currentState?.selectAyahIfIdle(g),
      );
    } finally {
      _cardOpen = false;
    }
    if (!mounted) return;
    _viewKeys[shownPage]?.currentState?.clearSelection();
  }

  void _toggleBar() {
    setState(() => _barVisible = !_barVisible);
  }

  Widget _barButton(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 26),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  /// الشريط السفلي: بحث (يمين) - فهرس (النص) - القارئ (شمال).
  Widget _buildBottomBar() {
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      alignment: Alignment.bottomCenter,
      child: _barVisible
          ? Directionality(
              textDirection: TextDirection.rtl,
              child: Material(
                color: const Color(0xFF1F6F5C),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _barButton(Icons.search, 'بحث', _openSearch),
                    _barButton(
                      Icons.format_list_bulleted,
                      'الفهرس',
                      () => Navigator.of(context).pushNamed('/index'),
                    ),
                    _barButton(
                      Icons.headphones,
                      'القارئ',
                      () => setState(() => _playerOpen = !_playerOpen),
                    ),
                  ],
                ),
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المصحف الشريف'),
        centerTitle: true,
        actions: const [HelpButton(helpKey: 'mushaf')],
        // أيقونة القائمة (☰) بتظهر لوحدها في الأبّ بار وتفتح الشريط الجانبي.
      ),
      drawer: _buildSideMenu(),
      body: Column(
        children: [
          Expanded(child: _buildReader()),
          _buildBottomBar(),
          // لوحة القارئ: Offstage بيخفيها من غير ما يقفل المشغّل، فالتلاوة
          // تكمّل حتى لو قفلت اللوحة.
          Offstage(
            offstage: !_playerOpen,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Material(
                  color: Theme.of(context).colorScheme.surfaceContainer,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        const Text(
                          'القارئ والتكرار',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'تحميل تلاوات',
                          icon: const Icon(Icons.download_for_offline_outlined),
                          onPressed: () =>
                              Navigator.of(context).pushNamed('/downloads'),
                        ),
                        IconButton(
                          tooltip: 'قفل',
                          icon: const Icon(Icons.keyboard_arrow_down),
                          onPressed: () => setState(() => _playerOpen = false),
                        ),
                      ],
                    ),
                  ),
                ),
                QuranMiniPlayer(
            key: _audioPlayerKey,
            startGlobalAyah: _page == null || _page!.ayahKeys().isEmpty
                ? 1
                : _globalAyahFromKey(
                    _page!.ayahKeys().first.$1,
                    _page!.ayahKeys().first.$2,
                  ),
            onAyahChanged: _onAudioAyahChanged,
          ),
              ],
            ),
          ),
          _buildPageControls(),
        ],
      ),
    );
  }

  Widget _buildReader() {
    if (_error != null && _page == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 44),
              const SizedBox(height: 12),
              const Text(
                'تعذر فتح المصحف',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _initialize,
                icon: const Icon(Icons.refresh),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
    }

    if (_page == null) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('بفتح المصحف...'),
          ],
        ),
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: Listener(
            onPointerDown: (event) {
              _holdOpened = false;
              if (_swipePointer == null) {
                _startHold(event.localPosition);
              } else {
                _cancelHold();
              }
              if (_swipePointer == null) {
                _swipePointer = event.pointer;
                _swipeStart = event.position;
              } else {
                _swipePointer = -1;
                _swipeStart = null;
              }
            },
            onPointerMove: (event) {
              final hs = _holdStart;
              if (hs != null && (event.localPosition - hs).distance > 18) {
                _cancelHold();
              }
            },
            onPointerUp: (event) {
              _cancelHold();
              final start = _swipeStart;
              if (_swipePointer == event.pointer && start != null) {
                final dx = event.position.dx - start.dx;
                final dy = (event.position.dy - start.dy).abs();
                if (!_loading &&
                    _viewController.scale <= 1.05 &&
                    dx.abs() >= 65 &&
                    dy < 90) {
                  if (dx > 0) {
                    final next = MushafPageNavigation.next(_currentPage);
                    if (next != null) _goToPage(next);
                  } else {
                    final previous = MushafPageNavigation.previous(
                      _currentPage,
                    );
                    if (previous != null) _goToPage(previous);
                  }
                }
              }
              _swipePointer = null;
              _swipeStart = null;
            },
            onPointerCancel: (_) {
              _cancelHold();
              _swipePointer = null;
              _swipeStart = null;
            },
            child: ColoredBox(
              color: const Color(0xFFECE8DD),
              child: QvpPageView(
                key: _viewKeys.putIfAbsent(
                  _currentPage,
                  () => GlobalKey<QvpPageViewState>(),
                ),
                page: _page!,
                controller: _viewController,
                layout: const QvpViewLayout(
                  padTop: 12,
                  padBottom: 12,
                  padSide: 10,
                  lineSpacing: 1,
                  fillHeight: false,
                ),
                paper: const Color(0xFFFFFDF7),
                defaultInk: '#231F20',
                onWordTap: (word, hit) => _toggleBar(),
                onDecorationTap: (decoration, hit) => _toggleBar(),
                onEmptyTap: _toggleBar,
                onSelectionChanged: _onLongSelect,
              ),
            ),
          ),
        ),
        if (_loading)
          Positioned(
            top: 12,
            left: 12,
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              elevation: 2,
              borderRadius: BorderRadius.circular(16),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 6),
                    Text('بجهّز الصفحة', style: TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ),
          ),
        // دايرة صغيرة في الركن طول ما فيه تحميل شغال: بتقول بينزل إيه
        // ونسبته، ولما تدوس عليها بتفتح صفحة التحميلات الحالية.
        Positioned(
          top: 12,
          right: 12,
          child: AnimatedBuilder(
            animation: DownloadManager.instance,
            builder: (context, _) {
              final dm = DownloadManager.instance;
              if (dm.activeCount == 0) return const SizedBox.shrink();
              final first = dm.tasks.first;
              final scheme = Theme.of(context).colorScheme;
              return Material(
                color: scheme.surface,
                elevation: 3,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () =>
                      Navigator.of(context).pushNamed('/current-downloads'),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(6, 4, 10, 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ProgressRing(
                          value: first.progress,
                          size: 24,
                          strokeWidth: 2.5,
                          showLabel: false,
                        ),
                        const SizedBox(width: 6),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 130),
                          child: Text(
                            dm.activeCount == 1
                                ? first.title
                                : '${dm.activeCount} تحميل',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _showTafsir() async {
    final surah = _selSurah;
    final ayah = _selAyah;
    if (surah == null || ayah == null) return;
    final global = _globalAyahFromKey(surah, ayah);
    final dm = DownloadManager.instance;
    await dm.refreshTafsir();
    if (!mounted) return;
    // Downloaded editions first; every edition loads on its own.
    final list = [...DownloadManager.tafsirs]
      ..sort((x, y) {
        final dx = dm.tafsirBytes.containsKey(x.id) ? 0 : 1;
        final dy = dm.tafsirBytes.containsKey(y.id) ? 0 : 1;
        return dx.compareTo(dy);
      });
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (ctx, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'تفسير ${_surahLabel(surah)} - الآية $ayah',
              textDirection: TextDirection.rtl,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            for (final t in list)
              _TafsirTile(
                key: ValueKey(t.id),
                info: t,
                global: global,
                repo: ref.read(quranRepositoryProvider),
              ),
          ],
        ),
      ),
    );
  }

  /// معنى الكلمة تحتها: السراج، وإلا التبيان، وإلا تذكرة الأريب، وإلا كلمات
  /// القرآن، وإلا رسالة إن مفيش معنى في مصادرنا.
  Widget _buildWordMeaning() {
    final small = Theme.of(context).textTheme.bodySmall;
    return FutureBuilder<WordMeanings>(
      future: _meaningsFuture,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: SizedBox(
              height: 2,
              width: 80,
              child: LinearProgressIndicator(),
            ),
          );
        }
        if (snap.hasError || snap.data == null) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text('تعذر تحميل معنى الكلمة.', style: small),
          );
        }
        final meanings = snap.data!;
        final first = meanings.firstBook;
        if (first == null) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              'مفيش معنى للكلمة دي في مصادرنا.',
              textDirection: TextDirection.rtl,
              style: small,
            ),
          );
        }
        final shown = meanings.forBook(first);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 110),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final e in shown)
                        Text(
                          e.isPhrase ? '${e.phrase}: ${e.meaning}' : e.meaning,
                          textAlign: TextAlign.center,
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(fontSize: 18, height: 1.6),
                        ),
                    ],
                  ),
                ),
              ),
              Text('من: ${meanings.bookNames[first][0]}', style: small),
              TextButton.icon(
                onPressed: () => _showAllMeanings(meanings),
                icon: const Icon(Icons.library_books_outlined),
                label: Text(
                  meanings.booksWithMeaning > 1
                      ? 'كل المعاني (${meanings.booksWithMeaning} كتب)'
                      : 'المعنى في كل الكتب',
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showAllMeanings(WordMeanings meanings) {
    final word = _selectedText ?? '';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.95,
        builder: (ctx, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'معاني: $word',
              textDirection: TextDirection.rtl,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            for (var b = 0; b < meanings.bookNames.length; b++) ...[
              const Divider(height: 24),
              Text(
                meanings.bookNames[b][0],
                textDirection: TextDirection.rtl,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                meanings.bookNames[b][1],
                textDirection: TextDirection.rtl,
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 4),
              if (meanings.forBook(b).isEmpty)
                Text(
                  'مفيش معنى للكلمة دي في الكتاب ده.',
                  textDirection: TextDirection.rtl,
                  style: Theme.of(ctx).textTheme.bodySmall,
                )
              else
                for (final e in meanings.forBook(b))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      e.isPhrase ? '${e.phrase}: ${e.meaning}' : e.meaning,
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(fontSize: 18, height: 1.7),
                    ),
                  ),
            ],
            const Divider(height: 24),
            Text(
              'المصدر: الموسوعة القرآنية quranpedia.net (إصدار 2026-11-21).',
              textDirection: TextDirection.rtl,
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  /// نافذة في نص الشاشة بتظهر لما تدوس على كلمة أو آية.
  /// مش بتغير حجم صفحة المصحف.
  void _showSelectionDialog() {
    if (_selectedText == null && _selectedKey == null) return;
    showDialog<void>(
      context: context,
      builder: (dctx) {
        final surah = _selSurah;
        final ayah = _selAyah;
        final hasAyah = surah != null && ayah != null;
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_selectedText != null)
                    Text(
                      _selectedText!,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  if (_selectedKey != null)
                    Text(
                      _selectedKey!,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                    ),
                  if (_selectedText != null && _meaningsFuture != null)
                    _buildWordMeaning(),
                  const SizedBox(height: 8),
                  if (_selectedWord != null && hasAyah)
                    OutlinedButton.icon(
                      onPressed: () {
                        final w = _selectedWord!;
                        Navigator.of(dctx).pop();
                        showQuranToolsDialog(
                          context,
                          sura: w.surah,
                          ayah: w.ayah,
                          word: int.tryParse('${w.word}') ?? 0,
                          wordText: w.text,
                        );
                      },
                      icon: const Icon(Icons.rule_outlined),
                      label: const Text('إعراب وتجويد وقراءات'),
                    ),
                  if (_wirdHere && hasAyah)
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(dctx).pop();
                        WirdMark.untilAyah(
                          context,
                          _globalAyahFromKey(surah, ayah),
                        );
                      },
                      icon: const Icon(Icons.done_all),
                      label: const Text('تمت القراءة حتى هنا'),
                    ),
                  if (hasAyah)
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(dctx).pop();
                        showShareAyahSheet(
                          context,
                          _globalAyahFromKey(surah, ayah),
                        );
                      },
                      icon: const Icon(Icons.share_outlined),
                      label: const Text('مشاركة الآية'),
                    ),
                  if (hasAyah)
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.of(dctx).pop();
                        _showTafsir();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.tertiary,
                        foregroundColor: Theme.of(context)
                            .colorScheme
                            .onTertiary,
                      ),
                      icon: const Icon(Icons.menu_book_outlined),
                      label: const Text('تفسير الآية كاملة'),
                    ),
                  TextButton(
                    onPressed: () => Navigator.of(dctx).pop(),
                    child: const Text('إغلاق'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// الأزرار بتظهر بس في صفحات الورد اللي لسه ما اتسجلتش.
  Future<void> _refreshWird() async {
    try {
      final v = await WirdMark.pageHasWird(_currentPage);
      if (mounted && v != _wirdHere) setState(() => _wirdHere = v);
    } catch (e) {
      debugPrint('refreshWird failed: $e');
    }
  }

  Future<void> _finishPage() => WirdMark.finishPage(context, _currentPage);

  Widget _buildPageControls() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton.filledTonal(
              tooltip: 'الصفحة التالية',
              onPressed: _loading
                  ? null
                  : () {
                      final next = MushafPageNavigation.next(_currentPage);
                      if (next != null) _goToPage(next);
                    },
              icon: const Icon(Icons.chevron_right),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$_currentPage / ${MushafPageNavigation.totalPages}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (_wirdHere)
                  TextButton.icon(
                    onPressed: _loading ? null : _finishPage,
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                    label: const Text('خلصت الصفحة'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
            IconButton.filledTonal(
              tooltip: 'الصفحة السابقة',
              onPressed: _loading
                  ? null
                  : () {
                      final previous = MushafPageNavigation.previous(
                        _currentPage,
                      );
                      if (previous != null) _goToPage(previous);
                    },
              icon: const Icon(Icons.chevron_left),
            ),
          ],
        ),
      ),
    );
  }
}

/// One tafsir edition in the sheet: reads the downloaded file at once; when not
/// downloaded it loads this ayah live and shows it as soon as it arrives.
class _TafsirTile extends StatefulWidget {
  const _TafsirTile({
    super.key,
    required this.info,
    required this.global,
    required this.repo,
  });
  final TafsirInfo info;
  final int global;
  final QuranRepository repo;

  @override
  State<_TafsirTile> createState() => _TafsirTileState();
}

class _TafsirTileState extends State<_TafsirTile> {
  String? _text;
  String? _error;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final local = await DownloadManager.instance.localTafsirText(
      widget.info.id,
      widget.global,
    );
    if (local != null) {
      if (mounted) {
        setState(() {
          _text = local;
          _offline = true;
        });
      }
      return;
    }
    try {
      final a = await widget.repo.getAyah(
        widget.global,
        edition: widget.info.id,
      );
      if (mounted) setState(() => _text = a.text);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل هذا التفسير (تأكد من الإنترنت).');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = Text(
      widget.info.name + (_offline ? '  (محمّل)' : ''),
      textDirection: TextDirection.rtl,
    );
    if (_text == null) {
      return ListTile(
        title: title,
        subtitle: _error == null
            ? null
            : Text(_error!, textDirection: TextDirection.rtl),
        trailing: _error == null
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.error_outline),
      );
    }
    return ExpansionTile(
      key: ValueKey('${widget.info.id}-open'),
      initiallyExpanded: true,
      title: title,
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: SelectableText(
            _text!,
            textDirection: TextDirection.rtl,
            style: const TextStyle(fontSize: 18, height: 1.8),
          ),
        ),
      ],
    );
  }
}

