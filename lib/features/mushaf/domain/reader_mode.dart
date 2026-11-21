enum ReaderMode { text, pageText, mushafImage }

abstract interface class MushafPageImageProvider {
  Future<String?> getPageImageUrl({required int page, required String mushafEdition});
}

// AlQuran Cloud CDN documents individual ayah images, not complete 604-page Mushaf scans.
// Implement this interface only after selecting and licensing a trusted page-image source.
