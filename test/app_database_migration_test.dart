import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rafiq/core/database/app_database.dart';
import 'package:rafiq/core/database/migrations.dart';

void main() {
  late Directory dir;
  late File file;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('rafiq_db_test');
    file = File('${dir.path}/db.sqlite');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// Builds a database the way version 1 of the app left it: the typed
  /// (empty) tables plus the hand-written rafiq_* tables holding user data.
  Future<void> makeV1Install() async {
    final db = _Raw(NativeDatabase(file, setup: (raw) {
      raw.execute('CREATE TABLE surahs (number INTEGER PRIMARY KEY)');
      raw.execute('CREATE TABLE bookmarks (id TEXT PRIMARY KEY)');
      raw.execute('''CREATE TABLE rafiq_mushaf_bookmarks (
        id TEXT PRIMARY KEY NOT NULL, page INTEGER NOT NULL, surah INTEGER NOT NULL,
        ayah INTEGER NOT NULL, word INTEGER NOT NULL, word_text TEXT NOT NULL,
        title TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL)''');
      raw.execute('''CREATE TABLE rafiq_exams (
        id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL, scope_label TEXT NOT NULL,
        created_at TEXT NOT NULL, json TEXT NOT NULL)''');
      raw.execute(
          "INSERT INTO rafiq_mushaf_bookmarks VALUES ('b1',5,2,255,1,'x','mine','2026-01-01')");
      raw.execute(
          "INSERT INTO rafiq_exams VALUES ('e1','Exam 1','Juz 1','2026-01-02','{}')");
      raw.execute('PRAGMA user_version = 1');
    }));
    await db.customSelect('SELECT 1').get();
    await db.close();
  }

  test('upgrading a v1 install keeps existing data and adds new tables',
      () async {
    await makeV1Install();
    final db = AppDatabase(executor: NativeDatabase(file));
    addTearDown(db.close);

    final marks = await db.getMushafBookmarks();
    expect(marks.single['id'], 'b1');
    expect(marks.single['title'], 'mine');
    expect((await db.getExamRows()).single['id'], 'e1');

    // tables that v1 never had now exist and work
    await db.saveMushafReadingPosition(42);
    expect(await db.getLastMushafPage(), 42);
    await db.saveMushafPageLines(page: 1, textLines: 15, ayahRows: [
      {'surah': 1, 'ayah': 1, 'first': 1, 'last': 2}
    ]);
    expect((await db.getCachedPageLineCounts(1, 1))[1], 15);

    // unused empty legacy tables are retired
    final left = await db
        .customSelect(
            "SELECT name FROM sqlite_master WHERE name IN ('surahs','bookmarks')")
        .get();
    expect(left, isEmpty);
  });

  test('a fresh install gets the full schema', () async {
    final db = AppDatabase(executor: NativeDatabase.memory());
    addTearDown(db.close);
    expect(await db.getLastMushafPage(), isNull);
    await db.saveMushafBookmark(
        id: 'a', page: 1, surah: 1, ayah: 1, word: 1, wordText: 'w');
    expect(await db.getMushafBookmarks(), hasLength(1));
  });

  test('a future column reaches existing installs without losing rows',
      () async {
    await makeV1Install();
    // first launch on version 2
    final v2 = AppDatabase(executor: NativeDatabase(file));
    await v2.getMushafBookmarks();
    await v2.close();

    // a later release adds a column in a version 3 step
    final v3 = AppDatabase(
      executor: NativeDatabase(file),
      migrations: [
        ...appMigrations,
        DbMigration(3, 'exams: add note', (db) async {
          await addColumnIfMissing(
              db, 'rafiq_exams', 'note', "TEXT NOT NULL DEFAULT ''");
        }),
      ],
    );
    addTearDown(v3.close);
    final rows =
        await v3.customSelect('SELECT id, title, note FROM rafiq_exams').get();
    expect(rows.single.read<String>('id'), 'e1');
    expect(rows.single.read<String>('title'), 'Exam 1');
    expect(rows.single.read<String>('note'), '');
    expect(v3.schemaVersion, 3);
  });
}

class _Raw extends GeneratedDatabase {
  _Raw(super.e);
  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => const [];
  @override
  Iterable<DatabaseSchemaEntity> get allSchemaEntities => const [];
  @override
  int get schemaVersion => 1;
  @override
  MigrationStrategy get migration =>
      MigrationStrategy(onCreate: (m) async {}, onUpgrade: (m, a, b) async {});
}
