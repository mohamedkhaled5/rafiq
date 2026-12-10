import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:rafiq/core/database/migrations.dart';

part 'app_database.g.dart';

/// Rafiq's local database.
///
/// Every table lives in ONE place: the versioned list in `migrations.dart`.
/// To add a column or a table, add a new step there (see that file). The
/// schema version is derived from that list, so it can never be forgotten.
///
/// The old typed Drift tables (Surahs, Ayahs, ...) were never read or written
/// by any feature, so they were retired in version 2.
@DriftDatabase(tables: [])
class AppDatabase extends _$AppDatabase {
  AppDatabase({QueryExecutor? executor, List<DbMigration>? migrations})
      : _migrations = migrations ?? appMigrations,
        super(executor ?? driftDatabase(name: 'rafiq_quran'));

  final List<DbMigration> _migrations;

  @override
  int get schemaVersion => _migrations.last.version;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => runMigrations(this, _migrations, from: 0),
        onUpgrade: (m, from, to) =>
            runMigrations(this, _migrations, from: from, to: to),
      );

  /// Updates only the display name; the saved Mushaf location remains unchanged.
  Future<void> renameMushafBookmark({
    required String id,
    required String title,
  }) async {
    await customStatement(
      'UPDATE rafiq_mushaf_bookmarks SET title = ? WHERE id = ?',
      [title, id],
    );
  }

  /// Kept so existing callers compile. Tables are created by the versioned
  /// migrations in migrations.dart, so there is nothing to do here.
  Future<void> ensureMushafStorage() async {}

  Future<void> saveMushafReadingPosition(int page) async {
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
    return customUpdate(
      'DELETE FROM rafiq_mushaf_bookmarks WHERE id = ?',
      variables: [Variable.withString(id)],
      updates: {},
      updateKind: UpdateKind.delete,
    );
  }

  // ---- Exam history (raw SQL, same approach as the Mushaf storage above, so
  // the generated app_database.g.dart does not need to be rebuilt). ----

  /// Kept so existing callers compile. Tables are created by the versioned
  /// migrations in migrations.dart, so there is nothing to do here.
  Future<void> ensureExamStorage() async {}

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
    await transaction(() async {
      await customStatement('DELETE FROM rafiq_exam_questions WHERE exam_id = ?', [id]);
      await customStatement('DELETE FROM rafiq_exams WHERE id = ?', [id]);
    });
  }

  // ---- Cache of printed text lines per Mushaf page (raw SQL, no rebuild). ----

  /// Kept so existing callers compile. Tables are created by the versioned
  /// migrations in migrations.dart, so there is nothing to do here.
  Future<void> ensureMushafLineStorage() async {}

  /// page -> number of text lines (banner and basmalah lines excluded).
  Future<Map<int, int>> getCachedPageLineCounts(int firstPage, int lastPage) async {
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
