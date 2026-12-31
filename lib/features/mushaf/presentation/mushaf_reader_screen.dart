import 'dart:async';

import 'package:rafiq/core/help/help_button.dart';
import 'package:rafiq/core/theme/rafiq_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qvp_flutter/qvp_flutter.dart';
import 'package:rafiq/core/providers/core_providers.dart';
import 'package:rafiq/features/search/presentation/mushaf_search_screen.dart';
import 'package:rafiq/features/mutashabihat/presentation/mutashabihat_screen.dart';
import 'package:rafiq/features/similar_ayat/presentation/similar_ayat_screen.dart';
import 'package:rafiq/features/sources/presentation/sources_screen.dart';
import 'package:rafiq/features/audio/presentation/quran_mini_player.dart';
import 'package:rafiq/features/mushaf/presentation/ayah_card_sheet.dart';

import 'package:rafiq/features/mushaf/data/last_read_store.dart';
import 'package:rafiq/features/wird/data/wird_hooks.dart';
import 'package:rafiq/features/wird/data/wird_store.dart';
import 'package:rafiq/features/wird/presentation/khatma_sheet.dart';
import 'package:rafiq/features/wird/presentation/wird_mark.dart';
import 'package:rafiq/features/mushaf/domain/page_navigation.dart';
import 'package:rafiq/features/downloads/data/download_manager.dart';
import 'package:rafiq/features/downloads/presentation/download_progress.dart';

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

class _MushafReaderScreenState extends ConsumerState<MushafReaderScreen>
    with SingleTickerProviderStateMixin {
  /// الشريط السفلي ظاهر أول ما تفتح، والضغطة على الشاشة تخفيه وتظهره.
  bool _barVisible = true;

  /// أنيميشن تقليب الصفحة: بيتشغّل من الأول مع كل انتقال لصفحة تانية،
  /// علشان التقليب يبان مش يحصل في لحظة.
  static const Duration _pageTurnDuration = Duration(milliseconds: 320);
  late final AnimationController _pageTurnController;

  /// ناحية التقليب: 1 لما الصفحة تزيد (الأنيميشن جاي من الشمال)، -1 للعكس.
  int _turnDirection = 1;
  bool _turnPending = false;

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
  QvpWordInfo? _selectedWord;
  bool _wirdHere = false;

  /// أرقام الآيات العامة لأطراف الورد الحالي (أول آية وآخر آية في كل نصيب).
  List<int> _wirdEdges = const <int>[];

  /// هوتلات تظليل الورد على الصفحة المعروضة، عشان نشيلها لوحدها من غير ما
  /// نمسح تظليل الصوت أو البحث.
  List<int> _wirdHighlightHandles = const <int>[];
  bool _bookmarkBusy = false;
  String? _pendingSearchKey;
  int _pendingSearchLen = 1;
  int? _pendingSearchPage;
  Offset? _swipeStart;
  int? _swipePointer;

  @override
  void initState() {
    super.initState();
    _pageTurnController = AnimationController(
      vsync: this,
      duration: _pageTurnDuration,
      value: 1,
    );
    _currentPage = MushafPageNavigation.validate(widget.initialPage);
    _initialize();
    WirdHooks.init();
    WirdStore.changes.addListener(_refreshWird);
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
        // صفحة جديدة: ألوان الزخرفة لازم تتطبق عليها من أول فريم.
        _appliedPageThemeKey = null;
        // هوتلات تظليل الورد بتاعة الصفحة القديمة مالهاش لازمة هنا.
        _wirdHighlightHandles = const <int>[];
      });

      // الصفحة الجديدة دخلت: نلعب أنيميشن التقليب من أوله.
      if (_turnPending) {
        _turnPending = false;
        _pageTurnController.forward(from: 0);
      }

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
        _applyPageTheme();
        _applyAudioHighlight(target);
        _applyPendingSearchHighlight();
        _applyWirdHighlight();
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
      _turnPending = false;

      if (mounted && request == _loadRequest) {
        setState(() {
          _loading = false;
          _error = 'تعذر تحميل الصفحة $target\n$error';
        });
      }
    }
  }
  void _goToPage(int page) {
    if (page < 1 || page > MushafPageNavigation.totalPages) return;
    if (page == _currentPage || _loading) return;

    // الصفحة اللي بعدها بتيجي من الشمال، واللي قبلها من اليمين.
    _turnDirection = page > _currentPage ? 1 : -1;
    _turnPending = true;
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

  /// تظليل البحث: الكلمة بلون حبرها على تظليل البحث.
  QvpHighlightStyle _searchHighlightStyle(RafiqColors rc) =>
      QvpHighlightStyle(
        mode: 'both',
        ink: QvpColor.fromColor(rc.onSearchHighlight),
        band: QvpColor.fromColor(rc.searchHighlight),
        ms: 180,
      );

  QvpHighlightStyle _audioHighlightStyle(RafiqColors rc) => QvpHighlightStyle(
    mode: 'band',
    band: QvpColor.fromColor(rc.audioHighlight),
    ms: 160,
    padX: 0.10,
    padY: 0.04,
  );

  /// أطراف الورد الحالي (أول آية وآخر آية في النصيب) — أخضر فاتح.
  QvpHighlightStyle _wirdEdgeHighlightStyle(RafiqColors rc) =>
      QvpHighlightStyle(
        mode: 'band',
        band: QvpColor.fromColor(rc.wirdHighlight),
        ms: 160,
        padX: 0.10,
        padY: 0.04,
      );

  /// يظلل أطراف الورد الحالي (أول آية وآخر آية في النصيب) على الصفحة دي.
  /// بيشيل تظليل الورد القديم بس، وسايب تظليل الصوت والبحث زي ما هو.
  void _applyWirdHighlight() {
    final qvp = _page;
    if (qvp == null || qvp.isDisposed) return;
    for (final handle in _wirdHighlightHandles) {
      qvp.removeHighlight(handle);
    }
    _wirdHighlightHandles = const <int>[];
    if (_wirdEdges.isEmpty) return;
    final page = _currentPage;
    final rc = RafiqColors.of(context);
    final handles = <int>[];
    for (final global in _wirdEdges) {
      final (surah, ayah) = _surahAyahFromGlobal(global);
      if (_atlas?.pageOf(surah, ayah) != page) continue;
      handles.add(qvp.highlight('$surah:$ayah', _wirdEdgeHighlightStyle(rc)));
    }
    _wirdHighlightHandles = handles;
  }

  /// التظليل بيتحط بعد الفريم اللي الصفحة بتترسم فيه، زي تظليل البحث بالظبط.
  void _scheduleWirdHighlight() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyWirdHighlight();
    });
  }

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
    qvp.highlight(T.words(wordIdx), _searchHighlightStyle(RafiqColors.of(context)));
  }

  /// يلوّن آية الصوت لو الصفحة دي هي صفحتها.
  void _applyAudioHighlight(int page) {
    final qvp = _page;
    if (qvp == null || qvp.isDisposed) return;
    final surah = _audioSurah;
    final ayah = _audioAyah;
    if (surah == null || ayah == null) return;
    if (_atlas?.pageOf(surah, ayah) != page) return;
    qvp.highlight('$surah:$ayah', _audioHighlightStyle(RafiqColors.of(context)));
  }

  /// مفتاح ألوان الصفحة اللي اتطبقت على الصفحة المعروضة دلوقتي.
  String? _appliedPageThemeKey;

  String _pageThemeKey(RafiqColors rc) =>
      '${rc.pageInk.toARGB32()}|${rc.pageOrnament.toARGB32()}';

  /// الصفحة نفسها: الحبر بيتغيّر من [QvpPageView]، والزخرفة (دواير أرقام
  /// الآيات وأرقامها، وعناوين السور، وعلامات الأجزاء والسجدة، ورقم الصفحة)
  /// بتتلوّن بلون الزخرفة بتاع النظام اللوني بدل حبر الصفحة.
  ///
  /// لو الإنجن رفض أي قاعدة، بنكمّل بحبر الصفحة زي ما هو بدل ما الصفحة تتقفل.
  void _applyPageTheme() {
    final page = _page;
    if (page == null || page.isDisposed) return;
    final rc = RafiqColors.of(context);
    final key = _pageThemeKey(rc);
    if (key == _appliedPageThemeKey) return;
    _appliedPageThemeKey = key;
    try {
      page.clearLayer(QvpLayer.theme);
      page.theme(
        QvpTheme(
          ayahMark: rc.pageOrnament,
          numeral: rc.pageOrnament,
          headers: rc.pageOrnament,
        ),
      );
      for (final kind in const [
        QvpDecorationKind.divisionMark,
        QvpDecorationKind.sajdahMark,
        QvpDecorationKind.pageNumber,
      ]) {
        page.style(Sel.decoration(kind), rc.pageOrnament, layer: QvpLayer.theme);
      }
    } catch (e) {
      debugPrint('page ornament theme failed: $e');
    }
    // التظليلات اللي على الصفحة بتاخد ألوانها الجديدة برضه.
    _applyAudioHighlight(_currentPage);
    _applyWirdHighlight();
  }

  /// لو المستخدم غيّر النظام اللوني أو شكل الصفحة، الصفحة المعروضة بتتظبط
  /// بعد الفريم، من غير ما نلمس بنية القارئ.
  void _schedulePageThemeIfNeeded() {
    final page = _page;
    if (page == null || page.isDisposed) return;
    if (_pageThemeKey(RafiqColors.of(context)) == _appliedPageThemeKey) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyPageTheme();
    });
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
      _wirdHighlightHandles = const <int>[];
      _page!.highlight(
        '$surah:$ayah',
        _audioHighlightStyle(RafiqColors.of(context)),
      );
      // clearHighlights مسح تظليل الورد كمان، فنرجعه على طول.
      _applyWirdHighlight();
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
    _pageTurnController.dispose();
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
    final colors = RafiqColors.of(context);
    final enabled = action != null;
    return InkWell(
      onTap: action == null
          ? null
          : () {
              Navigator.of(context).pop();
              action();
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: enabled
                  ? colors.mutedInk
                  : colors.mutedInk.withValues(alpha: 0.55),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: enabled ? colors.barInk : colors.mutedInk,
                ),
              ),
            ),
            if (trailing != null)
              Container(
                margin: const EdgeInsetsDirectional.only(start: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: colors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  trailing,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: colors.warning,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// بطاقة مميزة لأساس التطبيق (المتشابهات والاختبارات).
  Widget _featuredCard(IconData icon, String title, String subtitle, VoidCallback action) {
    final colors = RafiqColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 5, 12, 5),
      child: Material(
        color: colors.accentFill,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: () {
            Navigator.of(context).pop();
            action();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.barSurface,
                  ),
                  child: Icon(icon, size: 17, color: colors.accent),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: colors.accent,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.mutedInk,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_left, size: 16, color: colors.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// عنوان قسم في الدرج: كلمة صغيرة وخط رفيع بيوصل لآخر العرض.
  Widget _menuSection(String title) {
    final colors = RafiqColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: colors.mutedInk,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Container(height: 1, color: colors.lines)),
        ],
      ),
    );
  }

  Widget _buildSideMenu() {
    final nav = Navigator.of(context);
    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Row(
                children: [
                  Text(
                    'رفيق',
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                      color: RafiqColors.of(context).barInk,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      height: 2,
                      decoration: BoxDecoration(
                        color: RafiqColors.of(
                          context,
                        ).ornament.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ],
              ),
            ),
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
              _openKhatmaSheet,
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
              Icons.palette_outlined,
              'المظهر والألوان',
              () => nav.pushNamed('/appearance'),
            ),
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

  Widget _barButton(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool active = false,
  }) {
    final colors = RafiqColors.of(context);
    final foreground = active ? colors.accent : colors.mutedInk;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? colors.accentFill : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: foreground, size: 24),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 11,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// الشريط السفلي العائم: بحث (يمين) - الفهرس - الورد - القارئ (شمال).
  ///
  /// الشريط مش بلوك ملوّن بعرض الشاشة: ده شريط عايم فوق الصفحة، والزرار
  /// الشغّال بس هو اللي بياخد لون (القارئ وقت ما المشغّل مفتوح)، فالعين
  /// تروح للصفحة الأول.
  Widget _buildBottomBar() {
    final colors = RafiqColors.of(context);
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      alignment: Alignment.bottomCenter,
      child: _barVisible
          ? Directionality(
              textDirection: TextDirection.rtl,
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                // Material مش Container: عشان دوسة الزرار تبان (ink) على
                // سطح الشريط.
                child: Material(
                  color: colors.barSurface,
                  elevation: 6,
                  shadowColor: colors.pageShadow,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                    side: BorderSide(color: colors.lines),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 5,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _barButton(Icons.search, 'بحث', _openSearch),
                        _barButton(
                          Icons.format_list_bulleted,
                          'الفهرس',
                          () => Navigator.of(context).pushNamed('/index'),
                        ),
                        _barButton(
                          Icons.event_available_outlined,
                          'الورد',
                          _openKhatmaSheet,
                        ),
                        _barButton(
                          Icons.headphones,
                          'القارئ',
                          () => setState(() => _playerOpen = !_playerOpen),
                          active: _playerOpen,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }

  /// ورقة الختمات. لو المستخدم طلب يفتح موضعه، بننقله لصفحته.
  Future<void> _openKhatmaSheet() async {
    final page = await showKhatmaSheet(context);
    if (page != null && mounted) _goToPage(page);
  }

  @override
  Widget build(BuildContext context) {
    _schedulePageThemeIfNeeded();
    return Scaffold(
      drawer: _buildSideMenu(),
      body: Column(
        children: [
          // الشريط العلوي النحيف (الأدوات ☰ والعنوان وعلامة !) بيظهر ويختفي
          // مع الشريط السفلي بنفس الضغطة على الصفحة.
          _buildTopBar(),
          // الصفحة في ورقة بإطار، والجزء والسورة ورقم الصفحة جوه الورقة:
          // التلاتة ظاهرين دايماً ومش مربوطين بالشريط.
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: _buildPageCard(),
            ),
          ),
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
        ],
      ),
    );
  }

  /// الأبّ بار بقى جوه الصفحة مش في Scaffold، علشان يختفي مع الشريط السفلي
  /// بنفس الضغطة من غير ما الصفحة تتقفل وتتفتح من جديد.
  /// زرار دائري هادي لأدوات الشريط العلوي.
  Widget _topBarButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    final colors = RafiqColors.of(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.barSurface,
          border: Border.all(color: colors.lines),
        ),
        child: Icon(icon, size: 20, color: colors.barInk),
      ),
    );
  }

  /// شريط علوي نحيف: الأدوات (☰) والعنوان وعلامة (!)، بيسيب مساحة أكبر
  /// للصفحة من الأبّ بار القديم.
  Widget _buildTopBar() {
    final colors = RafiqColors.of(context);
    final topInset = MediaQuery.of(context).padding.top;
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      alignment: Alignment.topCenter,
      child: _barVisible
          ? Padding(
              padding: EdgeInsets.only(top: topInset),
              child: SizedBox(
                height: 50,
                child: Row(
                  children: [
                    Builder(
                      builder: (barContext) => _topBarButton(
                        icon: Icons.menu,
                        tooltip: 'الأدوات',
                        onPressed: () =>
                            Scaffold.of(barContext).openDrawer(),
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          'المصحف الشريف',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.barInk,
                          ),
                        ),
                      ),
                    ),
                    const HelpButton(helpKey: 'mushaf'),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
            )
          // الشريط مخفي: بنسيب مساحة شريط الحالة بس، عشان الصفحة ماتطلعش
          // تحت ساعة الموبايل.
          : SizedBox(
              height: topInset,
              width: double.infinity,
            ),
    );
  }

  /// الصفحة في ورقة بإطار زخرفي: الجزء والسورة فوقها ورقمها تحتها، جوه الورقة.
  Widget _buildPageCard() {
    final colors = RafiqColors.of(context);
    final hairline = colors.pageOrnament.withValues(alpha: 0.45);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.pagePaper,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.pageOrnament.withValues(alpha: 0.75),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.pageShadow,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      // خط تاني جوّه الإطار، زي تأطير صفحة المصحف.
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: colors.pageOrnament.withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            children: [
              _buildPageHeader(),
              Container(
                height: 1,
                margin: const EdgeInsets.symmetric(horizontal: 16),
                color: hairline,
              ),
              Expanded(child: _buildPageTurn(_buildReader())),
              Container(
                height: 1,
                margin: const EdgeInsets.symmetric(horizontal: 16),
                color: hairline,
              ),
              _buildPageNumber(),
            ],
          ),
        ),
      ),
    );
  }

  /// اسم السورة (أو السور) اللي على الصفحة الحالية، من أطلس المصحف.
  String _pageSurahLabel() {
    final atlas = _atlas;
    final numbers = <int>[];
    final range = atlas?.pageRange(_currentPage);
    if (range != null) {
      for (var s = range.first.$1; s <= range.last.$1; s++) {
        numbers.add(s);
      }
    } else {
      final page = _page;
      if (page != null) {
        for (final w in page.words) {
          if (!numbers.contains(w.surah)) numbers.add(w.surah);
        }
      }
    }
    if (numbers.isEmpty) return '';
    return numbers.map((n) => atlas?.surah(n)?.arabic ?? 'سورة $n').join(' • ');
  }

  /// رقم الجزء اللي الصفحة فيه. لو الصفحة فيها آخر آية في جزء وأول آية في
  /// اللي بعده، بنكتب الجزئين.
  String _pageJuzLabel() {
    final atlas = _atlas;
    final range = atlas?.pageRange(_currentPage);
    if (atlas == null || range == null) return '';
    final first = atlas.juzOf(range.first.$1, range.first.$2);
    final last = atlas.juzOf(range.last.$1, range.last.$2);
    if (first == null) return '';
    if (last == null || last == first) return 'الجزء $first';
    return 'الجزء $first-$last';
  }

  /// فوق الصفحة، جوه الورقة: الجزء على اليمين واسم السورة على الشمال.
  Widget _buildPageHeader() {
    final surah = _pageSurahLabel();
    final juz = _pageJuzLabel();
    if (surah.isEmpty && juz.isEmpty) return const SizedBox.shrink();
    final colors = RafiqColors.of(context);
    final style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: colors.pageOrnament,
    );
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // أول عنصر في RTL بيقع على يمين الشاشة.
          Text(juz, style: style),
          Flexible(
            child: Text(
              surah,
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.left,
            ),
          ),
        ],
      ),
    );
  }

  /// رقم الصفحة تحت الصفحة، جوه الورقة، وظاهر دايماً.
  Widget _buildPageNumber() {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Text(
        '$_currentPage / ${MushafPageNavigation.totalPages}',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: RafiqColors.of(context).pageOrnament,
        ),
      ),
    );
  }

  /// أنيميشن تقليب الصفحة: الصفحة الجديدة بتدخل من الناحية اللي جاية منها
  /// مع شفافية خفيفة، مش بتظهر مرة واحدة.
  Widget _buildPageTurn(Widget child) {
    return AnimatedBuilder(
      animation: _pageTurnController,
      builder: (context, page) {
        final t = Curves.easeOutCubic.transform(_pageTurnController.value);
        final dx = -0.18 * _turnDirection * (1 - t);
        return Opacity(
          opacity: 0.45 + 0.55 * t,
          child: FractionalTranslation(
            translation: Offset(dx, 0),
            child: page,
          ),
        );
      },
      child: child,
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
              color: RafiqColors.of(context).pagePaper,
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
                paper: RafiqColors.of(context).pagePaper,
                defaultInk: RafiqColors.of(context).pageInk,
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
  /// الصفحة دي عليها ورد لسه ما اتسجلش؟ بيحدد ظهور "تمت القراءة حتى هنا"
  /// في بطاقة الآية (الدوسة الطويلة)، وبيحدّث أطراف الورد اللي بتتظلل بالأخضر.
  Future<void> _refreshWird() async {
    try {
      final v = await WirdMark.pageHasWird(_currentPage);
      final edges = await WirdMark.portionEdges();
      if (!mounted) return;
      // لو الأطراف اتغيرت لازم setState: من غيره مفيش فريم جديد، والتظليل
      // بيتحط في post-frame callback فكان ممكن يستنى فريم تاني بعد كده.
      final edgesChanged = !_sameEdges(_wirdEdges, edges);
      if (edgesChanged || v != _wirdHere) {
        setState(() {
          _wirdEdges = edges;
          _wirdHere = v;
        });
      }
      _scheduleWirdHighlight();
    } catch (e) {
      debugPrint('refreshWird failed: $e');
    }
  }

  static bool _sameEdges(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
