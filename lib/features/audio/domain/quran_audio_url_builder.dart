class QuranAudioUrlBuilder {
  static const _base = 'https://cdn.islamic.network/quran';
  static const supportedBitrates = [32, 40, 48, 64, 128, 192];

  static String ayah({required int globalAyahNumber, required String edition, int bitrate = 128}) {
    if (globalAyahNumber < 1 || globalAyahNumber > 6236) {
      throw RangeError.range(globalAyahNumber, 1, 6236, 'globalAyahNumber');
    }
    _validate(bitrate);
    return '$_base/audio/$bitrate/${Uri.encodeComponent(edition)}/$globalAyahNumber.mp3';
  }

  static String surah({required int surahNumber, required String edition, int bitrate = 128}) {
    if (surahNumber < 1 || surahNumber > 114) throw RangeError.range(surahNumber, 1, 114);
    _validate(bitrate);
    return '$_base/audio-surah/$bitrate/${Uri.encodeComponent(edition)}/$surahNumber.mp3';
  }

  static void _validate(int bitrate) {
    if (!supportedBitrates.contains(bitrate)) throw ArgumentError.value(bitrate, 'bitrate');
  }
}
