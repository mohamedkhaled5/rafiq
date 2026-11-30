import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/core/providers/core_providers.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

class SurahDetailsScreen extends ConsumerWidget {
  const SurahDetailsScreen({super.key, required this.surah});

  final Surah surah;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ayahsState = ref.watch(surahAyahsProvider(surah.number));

    return Scaffold(
      appBar: AppBar(
 actions: [ const HelpButton(helpKey: 'surah_details') ],

        title: Text(surah.name, textDirection: TextDirection.rtl),
        centerTitle: true,
      ),
      body: ayahsState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.wifi_off, size: 42),
                const SizedBox(height: 12),
                const Text(
                  'تعذر تحميل آيات السورة.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                ),
                const SizedBox(height: 10),
                SelectableText(
                  _readableError(error),
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () =>
                      ref.invalidate(surahAyahsProvider(surah.number)),
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
        data: (ayahs) {
          if (ayahs.isEmpty) {
            return const Center(
              child: Text('لم يتم العثور على آيات لهذه السورة'),
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              _SurahHeader(surah: surah),
              const SizedBox(height: 16),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 22,
                  ),
                  child: _AyahFlow(ayahs: ayahs),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'النص معروض كما ورد من مصدر البيانات(alquran.cloud) دون إعادة صياغة أو تطبيع.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

String _readableError(Object error) {
  final message = error.toString();
  if (message.startsWith('NetworkFailure: ')) {
    return message.substring('NetworkFailure: '.length);
  }
  if (message.startsWith('ApiFailure: ')) {
    return message.substring('ApiFailure: '.length);
  }
  return message;
}

class _SurahHeader extends StatelessWidget {
  const _SurahHeader({required this.surah});

  final Surah surah;

  @override
  Widget build(BuildContext context) {
    final isMeccan = surah.revelationType.toLowerCase() == 'meccan';
    final revelation = isMeccan
        ? 'مكية'
        : surah.revelationType.toLowerCase() == 'medinan'
        ? 'مدنية'
        : surah.revelationType;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            surah.name,
            textDirection: TextDirection.rtl,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(surah.englishName),
          const SizedBox(height: 10),
          Text('$revelation • ${surah.numberOfAyahs} آية'),
        ],
      ),
    );
  }
}

class _AyahFlow extends StatelessWidget {
  const _AyahFlow({required this.ayahs});

  final List<QuranAyah> ayahs;

  @override
  Widget build(BuildContext context) {
    final markerColor = Theme.of(context).colorScheme.outline;
    final markerTextStyle = Theme.of(context).textTheme.labelSmall;

    return Text.rich(
      TextSpan(
        children: [
          for (final ayah in ayahs) ...[
            TextSpan(
              text: ayah.text,
              style: const TextStyle(
                fontSize: 27,
                height: 2.05,
                fontFamily: 'serif',
              ),
            ),
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Container(
                width: 31,
                height: 31,
                margin: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: markerColor),
                ),
                child: Text('${ayah.numberInSurah}', style: markerTextStyle),
              ),
            ),
            const TextSpan(text: ' '),
          ],
        ],
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.justify,
    );
  }
}
