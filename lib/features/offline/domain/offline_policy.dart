enum OfflineResource { quranArabicText, surahIndex, pageMetadata, bookmarks,
  readingPosition, memorizationPlans, translations, recitations, mushafPageImages }

class OfflinePolicy {
  static const initiallyAvailable = {
    OfflineResource.quranArabicText,
    OfflineResource.surahIndex,
    OfflineResource.pageMetadata,
    OfflineResource.bookmarks,
    OfflineResource.readingPosition,
    OfflineResource.memorizationPlans,
  };
  static bool isIncluded(OfflineResource resource) => initiallyAvailable.contains(resource);
}
