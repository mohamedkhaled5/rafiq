/// Reciters with a full ayah-by-ayah recording on the CDN (cdn.islamic.network).
/// Name -> edition id. The first five are the original ones.
/// Each id was checked on the CDN (ayah 1, 3000 and 6236 answer) at the
/// bitrate listed in [reciterBitrates].
const Map<String, String> quranReciters = {
  'العفاسي': 'ar.alafasy',
  'الحصري': 'ar.husary',
  'عبد الباسط': 'ar.abdulsamad',
  'المنشاوي': 'ar.minshawi',
  'محمد أيوب': 'ar.muhammadayyoub',
  'الحصري (المجود)': 'ar.husarymujawwad',
  'المنشاوي (المجود)': 'ar.minshawimujawwad',
  'عبد الباسط (مرتل)': 'ar.abdulbasitmurattal',
  'السديس': 'ar.abdurrahmaansudais',
  'الشريم': 'ar.saoodshuraym',
  'ماهر المعيقلي': 'ar.mahermuaiqly',
  'أحمد العجمي': 'ar.ahmedajamy',
  'الحذيفي': 'ar.hudhaify',
  'هاني الرفاعي': 'ar.hanirifai',
  'أبو بكر الشاطري': 'ar.shaatree',
  'محمد جبريل': 'ar.muhammadjibreel',
  'عبد الله بصفر': 'ar.abdullahbasfar',
  'أيمن سويد': 'ar.aymanswoaid',
  'إبراهيم الأخضر': 'ar.ibrahimakhbar',
};

/// Bitrate that exists on the CDN for each reciter (tried first).
const Map<String, int> reciterBitrates = {
  'ar.alafasy': 128,
  'ar.husary': 128,
  'ar.abdulsamad': 64,
  'ar.minshawi': 128,
  'ar.muhammadayyoub': 128,
  'ar.husarymujawwad': 128,
  'ar.minshawimujawwad': 64,
  'ar.abdulbasitmurattal': 64,
  'ar.abdurrahmaansudais': 64,
  'ar.saoodshuraym': 64,
  'ar.mahermuaiqly': 128,
  'ar.ahmedajamy': 128,
  'ar.hudhaify': 128,
  'ar.hanirifai': 64,
  'ar.shaatree': 128,
  'ar.muhammadjibreel': 128,
  'ar.abdullahbasfar': 64,
  'ar.aymanswoaid': 64,
  'ar.ibrahimakhbar': 32,
};
