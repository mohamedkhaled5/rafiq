import 'package:drift/drift.dart';

/// One step of the database's history. Steps run in order, once each, and
/// only on databases that have not seen them yet, so user data is kept.
///
/// HOW TO CHANGE THE DATABASE (add a column or a table):
///  1. Add a new [DbMigration] at the END of [appMigrations] with the next
///     version number. Never edit or reorder an old step: installed apps
///     have already run it.
///  2. Use [addColumnIfMissing] for a new column and
///     `CREATE TABLE IF NOT EXISTS` for a new table.
///  3. Update the methods in app_database.dart that read or write it.
///
/// Example, adding a note to saved exams:
///
///     DbMigration(3, 'exams: add note', (db) async {
///       await addColumnIfMissing(db, 'rafiq_exams', 'note', "TEXT NOT NULL DEFAULT ''");
///     }),
///
/// New columns need a DEFAULT (or be nullable) so existing rows stay valid.
class DbMigration {
  const DbMigration(this.version, this.name, this.run);

  final int version;
  final String name;
  final Future<void> Function(GeneratedDatabase db) run;
}

/// Runs the steps with `from < version <= to`, each inside a transaction.
Future<void> runMigrations(
  GeneratedDatabase db,
  List<DbMigration> migrations, {
  required int from,
  int? to,
}) async {
  for (final step in migrations) {
    if (step.version <= from) continue;
    if (to != null && step.version > to) continue;
    await db.transaction(() => step.run(db));
  }
}

/// Adds [column] to [table] unless it already exists. [definition] is the SQL
/// type and constraints, for example `INTEGER NOT NULL DEFAULT 0`.
Future<void> addColumnIfMissing(
  GeneratedDatabase db,
  String table,
  String column,
  String definition,
) async {
  final cols = await db.customSelect('PRAGMA table_info($table)').get();
  if (cols.any((r) => r.read<String>('name') == column)) return;
  await db.customStatement('ALTER TABLE $table ADD COLUMN $column $definition');
}

/// The legacy typed tables that nothing ever used (version 1 created them).
const _retiredTables = [
  'memorization_logs',
  'memorization_tasks',
  'memorization_plans',
  'reading_positions',
  'bookmarks',
  'ayah_texts',
  'editions',
  'ayahs',
  'surahs',
  'sync_states',
];

/// Every schema change since the app began. Version 1 was the first release
/// (typed tables only, schema owned by Drift). Version 2 brings all the
/// hand-written rafiq_* tables under versioning.
final List<DbMigration> appMigrations = [
  DbMigration(2, 'rafiq tables under versioning', (db) async {
    // IF NOT EXISTS: installs that already created these tables keep all rows.
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS rafiq_mushaf_reading_position (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        page INTEGER NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.customStatement('''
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
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS rafiq_exams (
        id TEXT PRIMARY KEY NOT NULL,
        title TEXT NOT NULL,
        scope_label TEXT NOT NULL,
        created_at TEXT NOT NULL,
        json TEXT NOT NULL
      )
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS rafiq_exam_questions (
        exam_id TEXT NOT NULL,
        position INTEGER NOT NULL,
        type TEXT NOT NULL,
        start_global INTEGER NOT NULL,
        end_global INTEGER NOT NULL,
        PRIMARY KEY (exam_id, position)
      )
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS rafiq_mushaf_page_lines (
        page INTEGER PRIMARY KEY NOT NULL,
        text_lines INTEGER NOT NULL
      )
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS rafiq_mushaf_ayah_lines (
        surah INTEGER NOT NULL,
        ayah INTEGER NOT NULL,
        page INTEGER NOT NULL,
        first_idx INTEGER NOT NULL,
        last_idx INTEGER NOT NULL,
        PRIMARY KEY (surah, ayah, page)
      )
    ''');

    // Retire the unused v1 typed tables, but only when they are empty, so a
    // table that somehow holds data is never dropped.
    for (final t in _retiredTables) {
      final exists = await db
          .customSelect(
              "SELECT 1 AS x FROM sqlite_master WHERE type='table' AND name = ?",
              variables: [Variable.withString(t)])
          .get();
      if (exists.isEmpty) continue;
      final n = await db.customSelect('SELECT COUNT(*) AS c FROM $t').getSingle();
      if (n.read<int>('c') == 0) {
        await db.customStatement('DROP TABLE $t');
      }
    }
  }),
];
