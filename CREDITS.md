# Credits and third-party data

What this repository ships that Rafiq did not make itself, where each piece came from, the version that is bundled here, and the licence it travels under. If you reuse anything from this repository, keep this file with it.

## 1. Mushaf page data — `assets/mushaf/pages/`

604 `.qvp` pages, 604 `.words.json` word sidecars and `atlas.qva`.

- **Source:** Quran.ws, `quran-engine` page data release **data-v0.5.0**, published 2026-10-14.
  https://github.com/quran-ws/quran-engine/releases/tag/data-v0.5.0
  CDN for the same release: https://cdn.quran.ws/qvp/v0.5.0/
- **Verified:** all 1209 files here are byte-identical to that release's `quran-engine-pages-hafs-kfgqpc.tar.gz` (tarball SHA-256 `ffc2f4f86893357ad82b864a09e7813d604760596b84202bdab1dd47cad569db`, matching the `.sha256` published with it). In data-v0.5.0 the pages are themselves byte-identical to data-v0.4.0; that release only added the ornament set, which this repository does not carry.
- **Upstream:** 604 pages of Hafs / KFGQPC page data, built from `quran-svg-elements` v1.1.2 with the QVP converter (`qvp-convert`, commit `5ddce47`).
- **Engine:** `packages/qvp_flutter` is the `qvp_flutter` 0.8.0 package, vendored with its own `LICENSE`.
- **Licence:** CC BY 4.0 for data and content, MIT for code. Attribution is waived when the material is used inside a product; it applies when the data itself is republished, as it is in this repository. Policy: https://quran.ws/docs/guidelines/licensing/
- **Attribution:**

  > Data from Quran.ws QVP mushaf page data by Quran.ws, licensed under CC BY 4.0.
  > Source: https://github.com/quran-ws/quran-engine/releases/tag/data-v0.5.0
  > Version: data-v0.5.0. Modified: no.

Quran.ws asks anyone publishing Qur'anic text to verify it against an authorised printed mushaf and to follow their corrections (`corrections@quran.ws`).

## 2. Word meanings (غريب القرآن) — `assets/word_meanings/gharib_meanings.json`

- **Source:** Quranpedia (الموسوعة القرآنية), https://quranpedia.net
- **Books in the file,** with their Quranpedia book numbers:

  | Book | Author | Quranpedia |
  | --- | --- | --- |
  | السراج في بيان غريب القرآن | محمد بن عبد العزيز الخضيري | `tafsir-book-2013` |
  | التبيان في تفسير غريب القرآن | ابن الهائم | `tafsir-book-27784` |
  | تذكرة الأريب في تفسير الغريب | ابن الجوزي | `tafsir-book-27761` |
  | كلمات القرآن | حسنين محمد مخلوف | book 1424 |

- **Version as bundled:** the app records «إصدار 2026-11-21» in `lib/features/word_meanings/data/word_meanings_repository.dart` and on the sources screen. The JSON itself carries no version field. Quranpedia dates its dumps (coverage from 2026-08-10, a book removal on 2026-11-30, 2026-12-19 current when this file was written), so 2026-11-21 is the edition date the app recorded, not a published dump tag.
- **Licence:** https://quranpedia.net/dumps/LICENSE.md — free to use inside apps; republishing the data, in full or in part, as a downloadable dataset requires crediting Quranpedia.net with a link and stating the version. This file is part of a public repository, so it carries that credit.
- **Their notice of 2026-11-30** removed 34 books for copyright reasons and asks anyone holding a copy to delete that content and stop distributing it. None of the four books above is among them.
- **Contemporary works** stay with their authors and publishers under their licence; السراج is a contemporary work.
- Content is continuously corrected; refresh a copy through https://quranpedia.net/api/v1/changes?since=

## 3. Sources the app calls at runtime (not in this repository)

- مركز تفسير للدراسات القرآنية — «مصحف سورة» Public API (`https://dev.surahapp.com/api/v1`): word-level إعراب, تجويد and قراءات, downloaded inside the app.
- AlQuran Cloud: Qur'an text (`quran-uthmani`) and the juz, hizb and manzil index.
- Recitations: played from the reciters' own sources, named on the app's sources screen.

## 4. Everything else

The application code, the exam and export layouts, the mutashabihat engine, the icon and the design are Mohamed Khaled's own work.
