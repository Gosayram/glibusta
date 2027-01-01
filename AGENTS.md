# AGENTS.md — Glibusta

Cross-platform book library app for Flibusta. Flutter + Rust native core via `flutter_rust_bridge`.

## Quick Reference

```bash
make help              # All available targets
make fix-all           # Auto-fix everything (Dart + Rust + Python + Markdown)
make check-all         # Verify everything (Dart analyze + clippy + rustfmt + ruff + shellcheck)
make build-android-aab # Build signed release AAB
```

## Stack

- **Flutter** ≥3.44 / **Dart** ≥3.10
- **Rust** (edition 2024) — `rust/` crate `glibusta_core` via `flutter_rust_bridge` 2.13.0
- **Riverpod** 3.3.1 — state management (hand-written providers + codegen mix)
- **Drift** 2.34.0 — SQLite ORM
- **Dio** 5.9.2 — HTTP client with interceptors
- **go_router** 17.3.0 — navigation
- **freezed** 3.2.5 + **json_serializable** 6.14.0 — immutable models
- **flex_color_scheme** 8.4.0 — theming
- **Target**: Android (API 21+), macOS

## Rust → Dart Bridge

### Regenerate after editing `rust/src/api/*.rs`

```bash
export PATH="$HOME/.cargo/bin:$PATH"
cd /path/to/project
flutter_rust_bridge_codegen generate
```

Config: `flutter_rust_bridge.yaml`

- `rust_input: crate::api`
- `rust_root: rust/`
- `dart_output: lib/src/rust/api`

### FRB generated code — DO NOT EDIT

All files under `lib/src/rust/` are auto-generated. Excluded from dart analyzer via `analysis_options.yaml`.

### Rust code lives in `rust/src/`

```
rust/src/
  api/api.rs      — Public API functions called from Dart
  api/models.rs   — Shared structs (NormalizedBook, ReaderBlock, etc.)
  book/           — All parsers: fb2, epub, mobi, rtf, txt, docx, archive
  lib.rs          — Entry point (has frb_generated mod)
```

### Rust quality

```bash
make rustfmt         # Format
make rust-clippy     # Lint (0 warnings expected)
make rust-bloat      # Binary size analysis
make rust-build-release  # Build with optimized release profile
```

## Makefile Targets (most used)

### Quality

| Target                    | Purpose                                                            |
| ------------------------- | ------------------------------------------------------------------ |
| `make fix-all`            | Format + fix + rustfmt + clippy fix + ruff                         |
| `make check-all`          | Analyze + rustfmt check + clippy + ruff + shellcheck + diagnostics |
| `make diagnostics-strict` | Dart analyzer with 0 tolerance                                     |
| `make test`               | Flutter tests                                                      |

### Build

| Target                         | Purpose                                                         |
| ------------------------------ | --------------------------------------------------------------- |
| `make pdfium`                  | Download + verify PDFium 152.0.7934.0 with Sigstore attestation |
| `make build-android-aab`       | Signed AAB (Play Store)                                         |
| `make build-android-apk-split` | Signed per-ABI APKs                                             |
| `make build-macos`             | Signed macOS DMG                                                |
| `make clean-intermediate`      | Remove `build/` and Android Rust output (runs after each build) |
| `make clean-build`             | Full clean including `rust/target/`, keeps `dist/`              |
| `make clean-all`               | Clean everything, `dist/` too                                   |
| `make release`                 | Run by CI on `main`: version, changelog, build, tag, release    |
| `make changelog`               | Write `CHANGELOG.md` from the commits (`cliff.toml`)            |

### Version

| Target            | Purpose                                          |
| ----------------- | ------------------------------------------------ |
| `make bump`       | Patch: 0.1.5+3 → 0.1.6+4 (syncs Rust Cargo.toml) |
| `make bump-minor` | Minor: 0.1.5+3 → 0.2.0+4                         |
| `make bump-build` | Build number only: 0.1.5+3 → 0.1.5+4             |

## Build Pipeline Order

For Android builds the sequence is:

1. `clean-artifacts` + `bump-build` + `rust-sync-version`
2. `rust-build-android` → `jniLibs/`
3. `flutter build` → artifacts and symbols go to `dist/releases/`
4. `clean-intermediate`, also when a step fails

There is no Docker build on purpose: Flutter ships no Android compiler for ARM Linux, so on
Apple Silicon it would need x86 emulation and a second copy of the Android SDK.

**Important**: `--obfuscate --split-debug-info` are set in Makefile. Debug symbols are archived next to the artifacts as `*-symbols.tar.gz`.

## Rust Release Profile

`rust/Cargo.toml`:

```toml
[profile.release]
opt-level = 2
lto = true
codegen-units = 1
panic = "abort"
strip = "symbols"
```

## Android Build Config

- `android/app/build.gradle.kts`: `splits.abi` = `arm64-v8a`, `armeabi-v7a` only (no universal, no x86_64)
- ProGuard/R8: `isMinifyEnabled = true`, `isShrinkResources = true`
- ProGuard rules: `android/app/proguard-rules.pro` — keep only Flutter embedding + JNI/native + Kotlin metadata

## Key Conventions

### Dart

- `very_good_analysis` with many overrides — see `analysis_options.yaml`
- `require_trailing_commas: true`
- `prefer_relative_imports: true`
- `avoid_catches_without_on_clauses: true` — always `on Object catch (e)`
- `unawaited_futures: true` — wrap non-awaited futures with `unawaited()`
- `page_width: 100`

### Rust

- `clippy::all` enabled, many pedantic suppressed — see `Cargo.toml`
- `frb_generated.rs` excluded via `#[allow(clippy::all, unused)]` in `lib.rs`
- `encoding_rs` for charset detection (Windows-1251, KOI8-R, etc.)

### Version sync

- `pubspec.yaml` version is the source of truth
- `make bump*` automatically syncs `rust/Cargo.toml` version via `rust-sync-version`

## Known Gotchas

1. **Flutter `--split-per-abi` post-build check fails** — APKs are built correctly but Flutter can't find unified APK. Handled with `|| true` in Makefile.

2. **FRB codegen needs `cargo-expand`** — auto-installed on first `flutter_rust_bridge_codegen generate`.

3. **`flutter_rust_bridge` version must match exactly** — Rust runtime and build-time codegen use `"=2.13.0"`; the Dart package is also pinned to `2.13.0`. Do not upgrade one side without the others and regenerated bridge output.

4. **Dart `lib/src/rust/**` excluded from analyzer\*\* — all FRB-generated code lives here. Never manually edit.

5. **`rust/target/` is gitignored** — must rebuild Rust on clean checkout.

6. **`build/symbols/` contains deobfuscation maps** — commit these for release builds so crash reports can be decoded.

7. **Android build fails: `irondash_engine_context` namespace** — AGP 9.x requires `namespace` in each plugin's `android/build.gradle`. The transitive dep `irondash_engine_context 0.1.1` lacks it. After `flutter pub get` (which resets pub-cache), re-patch:
   ```bash
   FILE="$HOME/.pub-cache/hosted/pub.dev/irondash_engine_context-0.1.1/android/build.gradle"
   if [ -f "$FILE" ]; then
     sed -i '' 's/compileSdkVersion 31/namespace "dev.irondash.engine_context"\n    compileSdkVersion 31/' "$FILE"
   fi
   ```
   **Permanent fix**: `android/build.gradle.kts` auto-adds `namespace` from `AndroidManifest.xml` for all library subprojects via `plugins.withId("com.android.library")`. No manual patching needed.

## Dependencies to Avoid Adding

- `get_it` / `injectable` — project uses Riverpod for DI
- `responsive_framework` — project has custom `AdaptiveContext`
- `extended_image` — project will use `cached_network_image`
- competing download/scheduling packages — downloads use `background_downloader`
- `wolt_modal_sheet` / `flash` / `animations` — existing solutions sufficient

## Rust Crate Purpose

| Crate                 | Purpose                                        |
| --------------------- | ---------------------------------------------- |
| `flutter_rust_bridge` | Dart ↔ Rust FFI bridge                         |
| `quick-xml`           | Streaming XML parsing (FB2, EPUB OPF)          |
| `encoding_rs`         | Windows-1251/KOI8-R charset decoding           |
| `zip` + `flate2`      | ZIP archive reading (EPUB, FB2.ZIP, DOCX, CBZ) |
| `image`               | Cover thumbnail generation                     |
| `sha2`                | SHA-256 file hashing                           |
| `regex`               | Chapter pattern matching                       |

`rayon` and `tokio` are not dependencies of this crate.

## Environment

```bash
# Required tools
flutter --version     # ≥3.44
dart --version        # ≥3.10
rustc --version       # ≥1.80
cargo --version
python3 --version     # For Makefile scripts
node --version        # For docs/config formatting (via nvm)
```

## Installed Rust Tools (brew + cargo)

### 🔍 Analysis & Inspection

| Tool            | Installed            | Purpose for this project                                                           |
| --------------- | -------------------- | ---------------------------------------------------------------------------------- |
| `cargo-bloat`   | `~/.cargo/bin/`      | Find which crates/functions eat most binary size. Run `make rust-bloat`            |
| `cargo-expand`  | `~/.cargo/bin/`      | Expand FRB macros to see generated code. Required by `flutter_rust_bridge_codegen` |
| `rust-analyzer` | `/opt/homebrew/bin/` | Language server for IDE support                                                    |

### 🛡️ Security & Linting

| Tool           | Installed            | Purpose for this project                                  |
| -------------- | -------------------- | --------------------------------------------------------- |
| `cargo-clippy` | `/opt/homebrew/bin/` | Rust linter. Run `make rust-clippy` (0 warnings expected) |
| `cargo-fmt`    | `/opt/homebrew/bin/` | Rust formatter. Run `make rustfmt`                        |

### 📦 Build & Bridge

| Tool                          | Installed       | Purpose for this project                                               |
| ----------------------------- | --------------- | ---------------------------------------------------------------------- |
| `flutter_rust_bridge_codegen` | `~/.cargo/bin/` | Generates Dart↔Rust bridge from `rust/src/api/`. Run after editing API |

### 🧪 Testing

| Tool   | Installed            | Purpose for this project                                                           |
| ------ | -------------------- | ---------------------------------------------------------------------------------- |
| `ltrs` | `/opt/homebrew/bin/` | LanguageTool spell-checker for Russian strings in Rust code. Run `make rust-lints` |

### 🛠️ Recommended but not yet installed

| Tool               | Install                        | Purpose                                               |
| ------------------ | ------------------------------ | ----------------------------------------------------- |
| `cargo-audit`      | `cargo install cargo-audit`    | Scan `Cargo.lock` for CVE vulnerabilities             |
| `cargo-deny`       | `cargo install cargo-deny`     | Block bad licenses, duplicate crates, vulnerabilities |
| `cargo-nextest`    | `cargo install cargo-nextest`  | Faster test runner (replaces `cargo test`)            |
| `cargo-llvm-cov`   | `cargo install cargo-llvm-cov` | Precise code coverage reports via LLVM                |
| `cargo-flamegraph` | `cargo install flamegraph`     | Visual flame graphs to find slow code paths           |
| `cargo-edit`       | `cargo install cargo-edit`     | `cargo add`/`cargo rm`/`cargo upgrade` commands       |
| `cargo-sort`       | `cargo install cargo-sort`     | Sort dependencies in Cargo.toml alphabetically        |
| `cargo-outdated`   | `cargo install cargo-outdated` | List all outdated dependencies                        |
