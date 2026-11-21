import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/core/database/app_database.dart';
import 'package:rafiq/features/quran/data/remote/alquran_cloud/alquran_cloud_client.dart';
import 'package:rafiq/features/quran/data/repositories/quran_repository_impl.dart';
import 'package:rafiq/features/quran/domain/repositories/quran_repository.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final alQuranCloudClientProvider = Provider<AlQuranCloudClient>((ref) =>
  AlQuranCloudClient.create());

final quranRepositoryProvider = Provider<QuranRepository>((ref) =>
  QuranRepositoryImpl(ref.watch(alQuranCloudClientProvider)));

final surahsProvider = FutureProvider((ref) =>
  ref.watch(quranRepositoryProvider).getSurahs());

/// Loads the Uthmani text for one surah when its details screen is opened.
final surahAyahsProvider =
    FutureProvider.family<List<QuranAyah>, int>((ref, surahNumber) {
  return ref.watch(quranRepositoryProvider).getSurah(surahNumber);
});
