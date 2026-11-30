import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/features/quran/data/offline_quran_data.dart';
import 'package:rafiq/features/mushaf/presentation/mushaf_reader_screen.dart';

/// Surah list from the Mushaf files bundled in the app (works offline).
final offlineSurahsProvider = FutureProvider((ref) async => (await OfflineQuranData.load()).surahs);

class SurahsScreen extends ConsumerWidget {
  const SurahsScreen({super.key, this.embedded = false});

  /// True when shown inside a tab of the index screen (no app bar of its own).
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(offlineSurahsProvider);

    final body = state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => _LoadError(
          message: 'تعذر تحميل قائمة السور',
          onRetry: () => ref.invalidate(offlineSurahsProvider),
        ),
        data: (surahs) {
          if (surahs.isEmpty) {
            return const Center(child: Text('لا توجد سور لعرضها'));
          }

          return ListView.separated(
            itemCount: surahs.length,
            padding: const EdgeInsets.symmetric(vertical: 8),
            separatorBuilder: (_, __) =>
                const Divider(height: 1, indent: 16, endIndent: 16),
            itemBuilder: (context, index) {
              final surah = surahs[index];
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 5,
                ),
                leading: CircleAvatar(child: Text('${surah.number}')),
                title: Text(
                  'سورة ${surah.name}',
                  textDirection: TextDirection.rtl,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  '${surah.englishName} • ${surah.numberOfAyahs} آية • ${surah.revelationType == 'Meccan'
                      ? 'مكية'
                      : surah.revelationType == 'Medinan'
                          ? 'مدنية'
                          : surah.revelationType}',
                ),
                trailing: const Icon(Icons.chevron_left),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MushafReaderScreen(
                        initialSurahNumber: surah.number,
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
    );

    if (embedded) return body;
    return Scaffold(
      appBar: AppBar(
 actions: [ const HelpButton(helpKey: 'surahs') ],

        title: const Text('القرآن الكريم'),
        centerTitle: true,
      ),
      body: body,
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}
