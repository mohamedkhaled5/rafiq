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
}
