class QuranSearchQuery {
  const QuranSearchQuery({required this.word, this.surah = 'all', this.languageOrEdition = 'ar'});
  final String word, surah, languageOrEdition;
  void validate() {
    if (word.trim().isEmpty) throw ArgumentError('Search word cannot be empty');
    if (surah != 'all') {
      final n = int.tryParse(surah);
      if (n == null || n < 1 || n > 114) throw ArgumentError('Surah must be all or 1..114');
    }
  }
}
