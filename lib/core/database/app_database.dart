import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

class Surahs extends Table {
  IntColumn get number => integer()();
  TextColumn get name => text()();
  TextColumn get englishName => text()();
  TextColumn get englishNameTranslation => text()();
  IntColumn get numberOfAyahs => integer()();
  TextColumn get revelationType => text()();
  @override
  Set<Column> get primaryKey => {number};
}

class Ayahs extends Table {
  IntColumn get number => integer()();
  IntColumn get surahNumber => integer().references(Surahs, #number)();
  IntColumn get numberInSurah => integer()();
  IntColumn get juz => integer()();
  IntColumn get page => integer()();
  IntColumn get hizbQuarter => integer()();
  IntColumn get manzil => integer()();
  IntColumn get ruku => integer()();
  BoolColumn get sajda => boolean().withDefault(const Constant(false))();
  @override
  Set<Column> get primaryKey => {number};
}

class Editions extends Table {
  TextColumn get identifier => text()();
  TextColumn get name => text()();
  TextColumn get englishName => text()();
  TextColumn get language => text()();
  TextColumn get format => text()();
  TextColumn get type => text()();
  TextColumn get direction => text()();
  @override
  Set<Column> get primaryKey => {identifier};
}

class AyahTexts extends Table {
  IntColumn get ayahNumber => integer().references(Ayahs, #number)();
  TextColumn get editionId => text().references(Editions, #identifier)();
  TextColumn get ayahText => text().named('text')();
  DateTimeColumn get fetchedAt => dateTime().withDefault(currentDateAndTime)();
  @override
  Set<Column> get primaryKey => {ayahNumber, editionId};
}

class Bookmarks extends Table {
  TextColumn get id => text()();
  IntColumn get ayahNumber => integer().references(Ayahs, #number)();
  TextColumn get title => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class ReadingPositions extends Table {
  TextColumn get id => text()();
  IntColumn get ayahNumber => integer().references(Ayahs, #number)();
  IntColumn get page => integer()();
  DateTimeColumn get updatedAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class MemorizationPlans extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  IntColumn get startAyah => integer()();
  IntColumn get endAyah => integer()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

class MemorizationTasks extends Table {
  TextColumn get id => text()();
  TextColumn get planId => text().references(MemorizationPlans, #id)();
  TextColumn get taskType => text()();
  IntColumn get startAyah => integer()();
  IntColumn get endAyah => integer()();
  DateTimeColumn get dueAt => dateTime()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  @override
  Set<Column> get primaryKey => {id};
}

class MemorizationLogs extends Table {
  TextColumn get id => text()();
  TextColumn get taskId => text().references(MemorizationTasks, #id)();
  DateTimeColumn get completedAt => dateTime()();
  IntColumn get rating => integer().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  @override
  Set<Column> get primaryKey => {id};
}

class SyncStates extends Table {
  TextColumn get resource => text()();
  DateTimeColumn get lastSyncedAt => dateTime().nullable()();
  TextColumn get status => text()();
  @override
  Set<Column> get primaryKey => {resource};
}

@DriftDatabase(
  tables: [
    Surahs,
    Ayahs,
    Editions,
    AyahTexts,
    Bookmarks,
    ReadingPositions,
    MemorizationPlans,
    MemorizationTasks,
    MemorizationLogs,
    SyncStates,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'rafiq_quran'));

  @override
  int get schemaVersion => 1;
  // Add this method inside AppDatabase, before deleteMushafBookmark or any other method.

  /// Updates only the display name; the saved Mushaf location remains unchanged.
  Future<void> renameMushafBookmark({
    required String id,
    required String title,
  }) async {
    await ensureMushafStorage();
    await customStatement(
      'UPDATE rafiq_mushaf_bookmarks SET title = ? WHERE id = ?',
      [title, id],
    );
  }

  Future<void> upsertSurahs(List<SurahsCompanion> rows) async {
    await batch((b) => b.insertAllOnConflictUpdate(surahs, rows));
  }

  Future<List<Surah>> getAllSurahs() => select(surahs).get();

  Future<void> saveAyahs(List<AyahsCompanion> rows) async {
    await batch((b) => b.insertAllOnConflictUpdate(ayahs, rows));
  }

  Future<void> saveAyahText(AyahTextsCompanion row) =>
      into(ayahTexts).insertOnConflictUpdate(row);

  Future<List<Ayah>> getAyahsForPage(int pageNumber) =>
      (select(ayahs)
            ..where((t) => t.page.equals(pageNumber))
            ..orderBy([(t) => OrderingTerm.asc(t.number)]))
          .get();

  Future<void> saveBookmark(BookmarksCompanion row) =>
      into(bookmarks).insertOnConflictUpdate(row);

  Future<List<Bookmark>> getBookmarks() => (select(
    bookmarks,
  )..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).get();

  Future<int> deleteBookmark(String id) =>
      (delete(bookmarks)..where((t) => t.id.equals(id))).go();

  /// Creates small local tables dedicated to the QVP Mushaf reader.
  /// They are intentionally independent from the API Ayahs table so the
  /// reader can persist a page even before Quran metadata has been cached.
  Future<void> ensureMushafStorage() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS rafiq_mushaf_reading_position (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        page INTEGER NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS rafiq_mushaf_bookmarks (
        id TEXT PRIMARY KEY NOT NULL,
        page INTEGER NOT NULL,
        surah INTEGER NOT NULL,
        ayah INTEGER NOT NULL,
        word INTEGER NOT NULL,
        word_text TEXT NOT NULL,
        title TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> saveMushafReadingPosition(int page) async {
    await ensureMushafStorage();

    await customStatement(
      '''
    INSERT INTO rafiq_mushaf_reading_position (id, page, updated_at)
    VALUES (1, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
      page = excluded.page,
      updated_at = excluded.updated_at
    ''',
      [page, DateTime.now().toIso8601String()],
    );
  }

  Future<int?> getLastMushafPage() async {
    await ensureMushafStorage();
    final rows = await customSelect(
      'SELECT page FROM rafiq_mushaf_reading_position WHERE id = 1 LIMIT 1',
    ).get();
    if (rows.isEmpty) return null;
    return rows.first.read<int>('page');
  }

  Future<void> saveMushafBookmark({
    required String id,
    required int page,
    required int surah,
    required int ayah,
    required int word,
    required String wordText,
    String title = '',
  }) async {
    await ensureMushafStorage();

    await customStatement(
      '''
    INSERT INTO rafiq_mushaf_bookmarks
      (id, page, surah, ayah, word, word_text, title, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
      page = excluded.page,
      surah = excluded.surah,
      ayah = excluded.ayah,
      word = excluded.word,
      word_text = excluded.word_text,
      title = excluded.title,
      created_at = excluded.created_at
    ''',
      [
        id,
        page,
        surah,
        ayah,
        word,
        wordText,
        title,
        DateTime.now().toIso8601String(),
      ],
    );
  }

  Future<List<Map<String, Object?>>> getMushafBookmarks() async {
    await ensureMushafStorage();
    final rows = await customSelect('''
      SELECT id, page, surah, ayah, word, word_text, title, created_at
      FROM rafiq_mushaf_bookmarks
      ORDER BY created_at DESC
      ''').get();
    return rows
        .map(
          (row) => <String, Object?>{
            'id': row.read<String>('id'),
            'page': row.read<int>('page'),
            'surah': row.read<int>('surah'),
            'ayah': row.read<int>('ayah'),
            'word': row.read<int>('word'),
            'wordText': row.read<String>('word_text'),
            'title': row.read<String>('title'),
            'createdAt': row.read<String>('created_at'),
          },
        )
        .toList(growable: false);
  }

  Future<int> deleteMushafBookmark(String id) async {
    await ensureMushafStorage();

    return customUpdate(
      'DELETE FROM rafiq_mushaf_bookmarks WHERE id = ?',
      variables: [Variable.withString(id)],
      updates: {},
      updateKind: UpdateKind.delete,
    );
  }

  // ---- Exam history (raw SQL, same approach as the Mushaf storage above, so
  // the generated app_database.g.dart does not need to be rebuilt). ----

  Future<void> ensureExamStorage() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS rafiq_exams (
        id TEXT PRIMARY KEY NOT NULL,
        title TEXT NOT NULL,
        scope_label TEXT NOT NULL,
        created_at TEXT NOT NULL,
        json TEXT NOT NULL
      )
    ''');
    await customStatement('''
      CREATE TABLE IF NOT EXISTS rafiq_exam_questions (
        exam_id TEXT NOT NULL,
        position INTEGER NOT NULL,
        type TEXT NOT NULL,
        start_global INTEGER NOT NULL,
        end_global INTEGER NOT NULL,
        PRIMARY KEY (exam_id, position)
      )
    ''');
  }

  /// Saves one exam and one row per question. [questions] items hold
  /// `position`, `type`, `startGlobal`, `endGlobal`.
  Future<void> saveExamRow({
    required String id,
    required String title,
    required String scopeLabel,
    required DateTime createdAt,
    required String json,
    required List<Map<String, Object>> questions,
  }) async {
    await ensureExamStorage();
    await transaction(() async {
      await customStatement(
        'INSERT OR REPLACE INTO rafiq_exams (id, title, scope_label, created_at, json) VALUES (?, ?, ?, ?, ?)',
        [id, title, scopeLabel, createdAt.toIso8601String(), json],
      );
      await customStatement('DELETE FROM rafiq_exam_questions WHERE exam_id = ?', [id]);
      for (final q in questions) {
        await customStatement(
          'INSERT INTO rafiq_exam_questions (exam_id, position, type, start_global, end_global) VALUES (?, ?, ?, ?, ?)',
          [id, q['position'], q['type'], q['startGlobal'], q['endGlobal']],
        );
      }
    });
  }

  Future<List<Map<String, Object?>>> getExamRows() async {
    await ensureExamStorage();
    final rows = await customSelect(
      'SELECT id, title, scope_label, created_at, json FROM rafiq_exams ORDER BY created_at DESC',
    ).get();
    return rows
        .map((r) => <String, Object?>{
              'id': r.read<String>('id'),
              'title': r.read<String>('title'),
              'scopeLabel': r.read<String>('scope_label'),
              'createdAt': r.read<String>('created_at'),
              'json': r.read<String>('json'),
            })
        .toList(growable: false);
  }

  /// Every saved question range with its exam, for overlap checks.
  Future<List<Map<String, Object?>>> getExamQuestionRanges() async {
    await ensureExamStorage();
    final rows = await customSelect('''
      SELECT q.exam_id, q.start_global, q.end_global, e.title, e.created_at
      FROM rafiq_exam_questions q
      JOIN rafiq_exams e ON e.id = q.exam_id
    ''').get();
    return rows
        .map((r) => <String, Object?>{
              'examId': r.read<String>('exam_id'),
              'start': r.read<int>('start_global'),
              'end': r.read<int>('end_global'),
              'title': r.read<String>('title'),
              'createdAt': r.read<String>('created_at'),
            })
        .toList(growable: false);
  }

  Future<void> deleteExamRow(String id) async {
    await ensureExamStorage();
    await transaction(() async {
      await customStatement('DELETE FROM rafiq_exam_questions WHERE exam_id = ?', [id]);
      await customStatement('DELETE FROM rafiq_exams WHERE id = ?', [id]);
    });
  }

  // ---- Cache of printed text lines per Mushaf page (raw SQL, no rebuild). ----

  Future<void> ensureMushafLineStorage() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS rafiq_mushaf_page_lines (
        page INTEGER PRIMARY KEY NOT NULL,
        text_lines INTEGER NOT NULL
      )
    ''');
    await customStatement('''
      CREATE TABLE IF NOT EXISTS rafiq_mushaf_ayah_lines (
        surah INTEGER NOT NULL,
        ayah INTEGER NOT NULL,
        page INTEGER NOT NULL,
        first_idx INTEGER NOT NULL,
        last_idx INTEGER NOT NULL,
        PRIMARY KEY (surah, ayah, page)
      )
    ''');
  }

  /// page -> number of text lines (banner and basmalah lines excluded).
  Future<Map<int, int>> getCachedPageLineCounts(int firstPage, int lastPage) async {
    await ensureMushafLineStorage();
    final rows = await customSelect(
      'SELECT page, text_lines FROM rafiq_mushaf_page_lines WHERE page BETWEEN ? AND ?',
      variables: [Variable.withInt(firstPage), Variable.withInt(lastPage)],
    ).get();
    return {for (final r in rows) r.read<int>('page'): r.read<int>('text_lines')};
  }

  /// [ayahRows] items: `surah`, `ayah`, `first`, `last` (line index inside the page, from 1).
  Future<void> saveMushafPageLines({
    required int page,
    required int textLines,
    required List<Map<String, int>> ayahRows,
  }) async {
    await ensureMushafLineStorage();
    await transaction(() async {
      await customStatement('DELETE FROM rafiq_mushaf_ayah_lines WHERE page = ?', [page]);
      for (final r in ayahRows) {
        await customStatement(
          'INSERT OR REPLACE INTO rafiq_mushaf_ayah_lines (surah, ayah, page, first_idx, last_idx) VALUES (?, ?, ?, ?, ?)',
          [r['surah'], r['ayah'], page, r['first'], r['last']],
        );
      }
      await customStatement(
        'INSERT OR REPLACE INTO rafiq_mushaf_page_lines (page, text_lines) VALUES (?, ?)',
        [page, textLines],
      );
    });
  }

  Future<List<Map<String, int>>> getAyahLineRows(int firstPage, int lastPage) async {
    await ensureMushafLineStorage();
    final rows = await customSelect(
      'SELECT surah, ayah, page, first_idx, last_idx FROM rafiq_mushaf_ayah_lines WHERE page BETWEEN ? AND ?',
      variables: [Variable.withInt(firstPage), Variable.withInt(lastPage)],
    ).get();
    return [
      for (final r in rows)
        {
          'surah': r.read<int>('surah'),
          'ayah': r.read<int>('ayah'),
          'page': r.read<int>('page'),
          'first': r.read<int>('first_idx'),
          'last': r.read<int>('last_idx'),
        },
    ];
  }
}
