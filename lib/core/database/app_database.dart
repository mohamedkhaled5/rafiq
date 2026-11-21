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
  IntColumn get number => integer()(); // Global ayah number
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

@DriftDatabase(tables: [Surahs, Ayahs, Editions, AyahTexts, Bookmarks,
  ReadingPositions, MemorizationPlans, MemorizationTasks, MemorizationLogs, SyncStates])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'rafiq_quran'));
  @override
  int get schemaVersion => 1;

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
      (select(ayahs)..where((t) => t.page.equals(pageNumber))..orderBy([(t) => OrderingTerm.asc(t.number)])).get();

  Future<void> saveBookmark(BookmarksCompanion row) =>
      into(bookmarks).insertOnConflictUpdate(row);

  Future<List<Bookmark>> getBookmarks() =>
      (select(bookmarks)..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).get();

  Future<int> deleteBookmark(String id) =>
      (delete(bookmarks)..where((t) => t.id.equals(id))).go();
}
