import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rafiq/app/rafiq_app.dart';
import 'package:rafiq/core/providers/core_providers.dart';
import 'package:rafiq/features/quran/domain/entities/quran_entities.dart';

void main() {
  testWidgets('Rafiq app opens the Quran surah list', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          surahsProvider.overrideWith(
            (ref) async => const <Surah>[
              Surah(
                number: 1,
                name: 'سُورَةُ الْفَاتِحَةِ',
                englishName: 'Al-Fatiha',
                englishNameTranslation: 'The Opening',
                numberOfAyahs: 7,
                revelationType: 'Meccan',
              ),
            ],
          ),
        ],
        child: const RafiqApp(),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('القرآن الكريم'), findsOneWidget);
    expect(find.text('سُورَةُ الْفَاتِحَةِ'), findsOneWidget);
  });
}
