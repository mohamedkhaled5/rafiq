# AlQuran Cloud endpoints used/planned

Base: `https://api.alquran.cloud/v1`

- `GET /surah`
- `GET /surah/{number}/{edition}`
- `GET /surah/{number}/editions/{editions}`
- `GET /ayah/{number}/{edition}`
- `GET /ayah/random` and `/ayah/random/{edition}`
- `GET /page/{number}/{edition}`
- `GET /juz/{number}/{edition}`
- `GET /hizbQuarter/{number}/{edition}`
- `GET /manzil/{number}/{edition}`
- `GET /ruku/{number}/{edition}`
- `GET /sajda/{edition}`
- `GET /edition`, `/edition/type/{type}`, `/edition/format/{format}`, `/edition/language/{lang}`
- `GET /search/{word}/{surah}/{language-or-edition}`
- `GET /meta`
- `GET /quran/{edition}`

CDN:
- Ayah audio: `https://cdn.islamic.network/quran/audio/{bitrate}/{edition}/{globalAyahNumber}.mp3`
- Surah audio: `https://cdn.islamic.network/quran/audio-surah/{bitrate}/{edition}/{surahNumber}.mp3`
- Individual ayah image: `https://cdn.islamic.network/quran/images/{surah}_{ayah}.png`

Search route's final parameter is documented as language; legacy examples also show edition identifiers. Confirm the desired edition behavior with a live request before relying on it.

Official references:
- https://alquran.cloud/api
- https://alquran.cloud/cdn
- https://alquran.cloud/terms-and-conditions
