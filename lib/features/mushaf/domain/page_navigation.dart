class MushafPageNavigation {
  static const totalPages = 604;
  static int validate(int page) {
    if (page < 1 || page > totalPages) throw RangeError.range(page, 1, totalPages, 'page');
    return page;
  }
  static int? next(int page) => page < totalPages ? page + 1 : null;
  static int? previous(int page) => page > 1 ? page - 1 : null;
}
