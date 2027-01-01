# Glibusta

[![CI](https://github.com/Gosayram/glibusta/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Gosayram/glibusta/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/license-Apache--2.0%20or%20GPL--3.0-green.svg)](#license)
[![ko-fi](https://img.shields.io/badge/ko--fi-support-ff5e5b.svg)](https://ko-fi.com/I2I81X6E3R)

An offline book library and reader for **Android 7+** and **macOS 12+**. It finds and downloads
books from the catalogues you configure, keeps them on the device and reads them aloud without
the internet. Flutter for the interface, Rust for parsing the books.

> [!IMPORTANT]
> A non-commercial project for private and educational use. It is not affiliated with Flibusta
> or any other library. Download only what the law of your country allows.

## Features

- **Read** EPUB, FB2, MOBI, AZW3, PDF, DjVu, DOCX, RTF, TXT, CBZ and CBR, also inside ZIP.
- **Find** books in several catalogues at once, OPDS included; go on with broken downloads.
- **Keep order** with collections, series, bookmarks, highlights, notes and quotes.
- **Adapt the page**: themes, fonts, margins, scrolling or pages, a mode for low vision.
- **Listen** to the selected text with [28 offline voices](#voices).
- **Stay private**: books, notes and statistics are stored on the device, with a backup to a file.

## Quick start

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or later; for macOS also
Xcode and [Rust](https://rustup.rs). The native libraries for Android are in the repository.

```bash
git clone https://github.com/Gosayram/glibusta.git
cd glibusta
cp .env-example .env   # then put the addresses of your catalogues there
flutter pub get
flutter run
```

`.env` is required for the build and is not committed. Its keys:

| Key                    | Value                                                       |
| ---------------------- | ----------------------------------------------------------- |
| `BASE_URL`             | Address of the main library                                 |
| `MIRRORS`              | Its mirrors, comma-separated                                |
| `OPDS_CATALOGS`        | `Name\|url\|search url with {searchTerms}`, comma-separated |
| `WEB_LIBRARIES`        | Sites without OPDS, opened in the browser: `Name\|url`      |
| `CONCURRENT_DOWNLOADS` | How many books are downloaded at once                       |

> [!WARNING]
> `.env` is packed into the app as plain text. Never put passwords there.

## Development

`make help` lists every target. The ones for each day:

| Command              | What it does                                          |
| -------------------- | ----------------------------------------------------- |
| `make bootstrap`     | Check the tools and offer to install the missing ones |
| `make check-fast`    | Formatting, analysis and Dart tests                   |
| `make check-all`     | The same plus Rust, Python, shell and Markdown        |
| `make fix-all`       | Format and fix everything that can be fixed by itself |
| `make test-native`   | Smoke test of the Dart and Rust bridge                |
| `make codegen-check` | Check that the generated code is up to date           |

```text
lib/core/        database, network, speech, platform services
lib/features/    library, search, catalog, reader, settings and others
rust/src/book/   parsers of the book formats
rust/src/api/    what Dart can call
makefiles/       build, quality and release targets
```

Conventions, the format of a commit and known problems are in [CLAUDE.md](CLAUDE.md).

## Release builds

| Command                        | Result in `dist/releases/` |
| ------------------------------ | -------------------------- |
| `make build-android-apk-split` | APKs for arm64 and armv7   |
| `make build-android-aab`       | Android App Bundle         |
| `make build-macos`             | DMG                        |
| `make build-all`               | All of the above           |

Android is signed with `.signing/release.keystore` and `android/key.properties`. macOS is signed
with `MACOS_CODESIGN_IDENTITY`; pass `MACOS_CODESIGN_IDENTITY=-` if you have no certificate. Keep
`*-symbols.tar.gz` of each release: crash reports cannot be read without it.

### Automatic releases

After a merge into `main` and a green CI the [Release](.github/workflows/release.yml) workflow runs
`make release`. [git-cliff](https://git-cliff.org) takes the next version and `CHANGELOG.md` from the
commits, then the commit, the tag and the GitHub release with the APKs and the DMG are published.

| Commit                      | In the changelog | Version before 1.0 |
| --------------------------- | ---------------- | ------------------ |
| `[FEATURE]`, `[ADD]`        | Added            | 0.**x**.0          |
| `[BREAKING]`                | Added, marked    | 0.**x**.0          |
| `[UPD]`, `[REFACTOR]`       | Changed          | 0.0.**x**          |
| `[REMOVE]`                  | Removed          | 0.0.**x**          |
| `[FIX]`, `[BUGFIX]`         | Fixed            | 0.0.**x**          |
| `[SECURITY]`                | Security         | 0.0.**x**          |
| `[CI]`, `[DOCS]` and others | Not shown        | No release         |

The repository needs the secrets `SOPS_MASTER_KEY`, `ANDROID_KEYSTORE_BASE64` (the keystore) and
`ANDROID_SIGNING_CONFIG` (the text of `.key-generate.conf`).

## Voices

Voices are downloaded in Settings → «Голоса для чтения вслух» from the sites of their authors and
checked by SHA-256. The app lists them from the best to the worst:

| Voices                                                                 | Speakers | Download          | Licence                                          |
| ---------------------------------------------------------------------- | -------: | ----------------- | ------------------------------------------------ |
| [Silero v5](https://github.com/snakers4/silero-models)[^silero]        |        5 | 162 MB            | CC BY-NC-SA 4.0                                  |
| [Supertonic 3](https://huggingface.co/Supertone/supertonic-3)          |       10 | 138 MB            | OpenRAIL-M                                       |
| [Piper](https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models) |        4 | 20 MB per voice   | CC0; Ruslan CC BY-NC-SA 4.0; Irina not stated    |
| [RHVoice](https://github.com/RHVoice/RHVoice)                          |       14 | 6–18 MB per voice | CC BY-NC-ND 4.0 for a part, see its licence page |

Silero is first because it alone puts the stress by the meaning of the sentence. RHVoice is the
smallest and fastest, but sounds like a machine, so it is last. Inside an engine the voices are
ordered by the cleanness of the sound (DNSMOS) and the mistakes of speech recognition on the same
text; the first voice of Supertonic is chosen by ear. All read Russian, Supertonic reads English too.

**Before any commercial use** remove Silero, RHVoice, Ruslan and Irina from
`lib/core/speech/voice_catalog.dart`.

[^silero]: Android only, and only in a build for yourself: `flutter build apk --release --split-per-abi --dart-define=SILERO=true`. Do not share such an app, see [License](#license).

## License

The source code is under [Apache-2.0](LICENSE) **or**
[GPL-3.0-or-later](LICENSES/GPL-3.0-or-later.txt), at your option. Two exceptions follow from the
parts it uses:

- **The built app is under GPL-3.0-or-later**, as it contains espeak-ng (inside
  [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) 1.13) and RHVoice. If you share an APK or a
  DMG, give a link to the source code of the same version.
- **`lib/core/speech/silero.dart` is under [CC BY-NC-SA 4.0](LICENSES/CC-BY-NC-SA-4.0.txt)**, as a
  port of [silero-tts-onnx](https://github.com/some1-in-here/silero-tts-onnx). It cannot be shared
  together with the GPL parts, so ordinary builds leave it out.

Notices: [RHVoice and its parts](LICENSES/RHVoice.txt); the others are in the app, in the licences
of «О приложении».
