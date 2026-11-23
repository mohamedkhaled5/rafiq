import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qvp_flutter/qvp_flutter.dart';
import 'package:rafiq/core/providers/core_providers.dart';

import 'package:rafiq/features/mushaf/domain/page_navigation.dart';

class MushafReaderScreen extends ConsumerStatefulWidget {
  const MushafReaderScreen({
    super.key,
    this.initialPage = 1,
    this.initialSurahNumber,
  });

  final int initialPage;
  final int? initialSurahNumber;

  @override
  ConsumerState<MushafReaderScreen> createState() => _MushafReaderScreenState();
}

class _MushafReaderScreenState extends ConsumerState<MushafReaderScreen> {
  QvpEngine? _engine;
  QvpAtlas? _atlas;
  QvpPage? _page;

  final QvpViewController _viewController = QvpViewController();

  int _currentPage = 1;
  int _loadRequest = 0;

  bool _loading = true;
  String? _error;
  String? _selectedText;
  QvpWordInfo? _selectedWord;
  String? _selectedKey;
  bool _bookmarkBusy = false;
  Offset? _swipeStart;
  int? _swipePointer;

  @override
  void initState() {
    super.initState();
    _currentPage = MushafPageNavigation.validate(widget.initialPage);
    _initialize();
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

      await _loadPage(_currentPage);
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

      newPage = null;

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
      _selectedText = word.text;
      _selectedKey =
          'السورة ${word.surah} • الآية ${word.ayah} • الكلمة ${word.word}';
    });
    debugPrint('Selected Quran word: ${word.wordKey} | ${word.text}');
  }

  void _selectDecoration(QvpDecorationInfo decoration) {
    if (decoration.surah <= 0 || decoration.ayah <= 0) return;

    setState(() {
      _selectedWord = null;
      _selectedText = null;
      _selectedKey = 'السورة ${decoration.surah} • الآية ${decoration.ayah}';
    });
  }

  void _fitPage() {
    if (_page == null) return;
    _viewController.reset();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _page != null) _viewController.fit();
    });
  }

  void _goToPage(int page) {
    if (page < 1 || page > MushafPageNavigation.totalPages) return;
    if (page == _currentPage || _loading) return;

    _viewController.reset();
    _loadPage(page);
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
                      separatorBuilder: (_, __) => const Divider(height: 1),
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
    _loadRequest++;
    _page?.dispose();
    _atlas?.dispose();
    _engine?.dispose();
    _viewController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المصحف الشريف'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'اختبارات القرآن',
            onPressed: () => Navigator.of(context).pushNamed('/exams'),
            icon: const Icon(Icons.quiz_outlined),
          ),
          IconButton(
            tooltip: 'فهرس السور',
            onPressed: () => Navigator.of(context).pushNamed('/surahs'),
            icon: const Icon(Icons.list_alt),
          ),
          IconButton(
            tooltip: 'علاماتي المرجعية',
            onPressed: _bookmarkBusy ? null : _showBookmarks,
            icon: const Icon(Icons.bookmarks_outlined),
          ),
          IconButton(
            tooltip: 'حفظ الصفحة أو موضع الكلمة',
            onPressed: _page == null || _bookmarkBusy
                ? null
                : _saveCurrentBookmark,
            icon: const Icon(Icons.bookmark_add_outlined),
          ),
          IconButton(
            tooltip: 'ملاءمة الصفحة',
            onPressed: _page == null ? null : _fitPage,
            icon: const Icon(Icons.fit_screen),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _buildReader()),
          _buildSelectionInfo(),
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
      return const Center(child: CircularProgressIndicator());
    }

    return Stack(
      children: [
        Positioned.fill(
          child: Listener(
            onPointerDown: (event) {
              if (_swipePointer == null) {
                _swipePointer = event.pointer;
                _swipeStart = event.position;
              } else {
                _swipePointer = -1;
                _swipeStart = null;
              }
            },
            onPointerUp: (event) {
              final start = _swipeStart;
              if (_swipePointer == event.pointer && start != null) {
                final dx = event.position.dx - start.dx;
                final dy = (event.position.dy - start.dy).abs();
                if (!_loading &&
                    _viewController.scale <= 1.05 &&
                    dx.abs() >= 65 &&
                    dy < 90) {
                  if (dx < 0) {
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
              _swipePointer = null;
              _swipeStart = null;
            },
            child: ColoredBox(
              color: const Color(0xFFECE8DD),
              child: QvpPageView(
                key: ValueKey(_currentPage),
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
                onWordTap: (word, hit) => _selectWord(word),
                onDecorationTap: (decoration, hit) =>
                    _selectDecoration(decoration),
                onEmptyTap: () {
                  setState(() {
                    _selectedWord = null;
                    _selectedText = null;
                    _selectedKey = null;
                  });
                },
              ),
            ),
          ),
        ),
        if (_loading)
          const Positioned(
            top: 12,
            left: 12,
            child: CircularProgressIndicator(),
          ),
      ],
    );
  }

  Widget _buildSelectionInfo() {
    if (_selectedText == null && _selectedKey == null) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Column(
        children: [
          if (_selectedText != null)
            Text(
              _selectedText!,
              textDirection: TextDirection.rtl,
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
            ),
          if (_selectedKey != null)
            Text(_selectedKey!, textDirection: TextDirection.rtl),
        ],
      ),
    );
  }

  Widget _buildPageControls() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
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
              icon: const Icon(Icons.chevron_right),
            ),
            Text(
              '$_currentPage / ${MushafPageNavigation.totalPages}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            IconButton.filledTonal(
              tooltip: 'الصفحة التالية',
              onPressed: _loading
                  ? null
                  : () {
                      final next = MushafPageNavigation.next(_currentPage);
                      if (next != null) _goToPage(next);
                    },
              icon: const Icon(Icons.chevron_left),
            ),
          ],
        ),
      ),
    );
  }
}
