ifndef BUILD_MK
BUILD_MK := 1

APP_NAME ?= glibusta
APP_VERSION = $(shell $(PYTHON) $(PUBSPEC_VALUE_SCRIPT) version 2>/dev/null || printf "0.0.0+0")
APP_ARTIFACT_VERSION = $(subst +,_,$(APP_VERSION))

GIT_CLIFF ?= git-cliff
# The changelog starts after this commit, the state of main before the first release.
CHANGELOG_BASE ?= 2a46e889e80cf480bee4603b4ab022c5229e6e76
RELEASE_FILES := CHANGELOG.md pubspec.yaml rust/Cargo.toml rust/Cargo.lock

DIST_DIR ?= dist/releases
BUILD_DIR ?= build
ANDROID_APK_SOURCE ?= $(BUILD_DIR)/app/outputs/flutter-apk/app-release.apk
ANDROID_AAB_SOURCE ?= $(BUILD_DIR)/app/outputs/bundle/release/app-release.aab
ANDROID_APK_SPLIT_DIR ?= $(BUILD_DIR)/app/outputs/flutter-apk
MACOS_APP_SOURCE ?= $(BUILD_DIR)/macos/Build/Products/Release/$(APP_NAME).app

ANDROID_APK_ARTIFACT ?= $(DIST_DIR)/$(APP_NAME)-$(APP_ARTIFACT_VERSION).apk
ANDROID_AAB_ARTIFACT ?= $(DIST_DIR)/$(APP_NAME)-$(APP_ARTIFACT_VERSION).aab
MACOS_DMG_ARTIFACT ?= $(DIST_DIR)/$(APP_NAME)-$(APP_ARTIFACT_VERSION)-macos.dmg
MACOS_ENTITLEMENTS ?= macos/Runner/Release.entitlements
MACOS_DMG_STAGING ?= $(BUILD_DIR)/macos_dmg_staging

MACOS_CODESIGN_IDENTITY ?= GoSayram Glibusta
# Ad hoc ("-") has no team, and the hardened runtime would refuse the app its own libraries.
MACOS_CODESIGN_OPTIONS = $(if $(filter -,$(MACOS_CODESIGN_IDENTITY)),,--timestamp --options runtime)

DEBUG_INFO_ANDROID ?= $(BUILD_DIR)/symbols/android
DEBUG_INFO_MACOS ?= $(BUILD_DIR)/symbols/macos

# Gradle's launcher loads its native platform support before it reads
# gradle.properties. Pass the Java 21 native-access flag through Flutter to
# the wrapper as well, so a clean Android build does not emit the warning.
GRADLE_NATIVE_ACCESS_OPTS := --enable-native-access=ALL-UNNAMED
FLUTTER_WITH_GRADLE_NATIVE_ACCESS := GRADLE_OPTS="$${GRADLE_OPTS:+$${GRADLE_OPTS} }$(GRADLE_NATIVE_ACCESS_OPTS)" $(FLUTTER)
FLUTTER_BUILD_APK := $(FLUTTER_WITH_GRADLE_NATIVE_ACCESS) build apk --release --obfuscate --split-debug-info=$(DEBUG_INFO_ANDROID)
FLUTTER_BUILD_APK_SPLIT := $(FLUTTER_WITH_GRADLE_NATIVE_ACCESS) build apk --release --split-per-abi --target-platform android-arm,android-arm64 --obfuscate --split-debug-info=$(DEBUG_INFO_ANDROID)
FLUTTER_BUILD_AAB := $(FLUTTER_WITH_GRADLE_NATIVE_ACCESS) build appbundle --release --obfuscate --split-debug-info=$(DEBUG_INFO_ANDROID)
FLUTTER_BUILD_MACOS := $(FLUTTER) build macos --release --obfuscate --split-debug-info=$(DEBUG_INFO_MACOS)
CARGO_BUILD_RELEASE := cd rust && cargo build --release
CARGO_CHECK := cd rust && cargo check
# The repository default is rust/.cargo/config.toml ([build] jobs = 4).
# CARGO_BUILD_JOBS remains an explicit per-invocation override for CI or a
# developer who deliberately wants a different limit.
ANDROID_NDK_HOME ?= $(or $(ANDROID_NDK_ROOT),$(ANDROID_NDK_LATEST_HOME),$(HOME)/Library/Android/sdk/ndk/29.0.13846066)
ANDROID_NDK_PREBUILT_DIR := $(firstword $(wildcard $(ANDROID_NDK_HOME)/toolchains/llvm/prebuilt/*))
ANDROID_NDK_TOOLCHAIN_BIN := $(ANDROID_NDK_PREBUILT_DIR)/bin
ANDROID_NDK_SYSROOT_LIB := $(ANDROID_NDK_PREBUILT_DIR)/sysroot/usr/lib
ANDROID_RUST_API_LEVEL ?= 21
ANDROID_LINK_SHIMS := $(CURDIR)/rust/android-link-shims
JNILIBS_DIR := android/app/src/main/jniLibs
ANDROID_16K_RUSTFLAGS := -C link-arg=-Wl,-z,max-page-size=16384
ANDROID_CXX_RUNTIME_RUSTFLAGS := -C link-arg=-lc++_shared
ANDROID_ARM64_LIBCXX_SHARED := $(ANDROID_NDK_SYSROOT_LIB)/aarch64-linux-android/libc++_shared.so
ANDROID_ARMV7_LIBCXX_SHARED := $(ANDROID_NDK_SYSROOT_LIB)/arm-linux-androideabi/libc++_shared.so
ANDROID_16K_CHECK := $(PYTHON) scripts/check_android_16k.py
# Android's bionic libc has no `lutimes`.  UnRAR only reaches this call while
# restoring a symlink's metadata; CBR pages are read into memory instead.
UNRAR_NG_ANDROID_CXXFLAGS := -Dlutimes=utimes

##@ Build

.PHONY: rust-build-release
rust-build-release: require-rust ## Build Rust native library in release mode
	@$(PRINT_STEP) "Building Rust library (release)"
	$(CARGO_BUILD_RELEASE)
	@ls -lh rust/target/release/libglibusta_core.* 2>/dev/null || true
	@$(PRINT_OK) "Rust release build complete"

.PHONY: require-android-ndk
require-android-ndk:
	@test -d "$(ANDROID_NDK_HOME)" || { $(PRINT_ERROR) "Android NDK not found: $(ANDROID_NDK_HOME). Set ANDROID_NDK_HOME to an installed NDK."; exit 1; }
	@test -d "$(ANDROID_NDK_PREBUILT_DIR)" || { $(PRINT_ERROR) "Android NDK host toolchain not found under $(ANDROID_NDK_HOME)/toolchains/llvm/prebuilt. Install a host-compatible NDK or set ANDROID_NDK_HOME."; exit 1; }
	@test -x "$(ANDROID_NDK_TOOLCHAIN_BIN)/llvm-ar" || { $(PRINT_ERROR) "Android NDK host toolchain is incomplete: $(ANDROID_NDK_TOOLCHAIN_BIN)."; exit 1; }

.PHONY: rust-build-android
rust-build-android: require-rust require-android-ndk ## Build Rust native libraries for Android (arm64-v8a + armeabi-v7a)
	@$(PRINT_STEP) "Building Rust libraries for Android"
	@export ANDROID_NDK_HOME="$(ANDROID_NDK_HOME)"; \
	export CXXFLAGS="$${CXXFLAGS:+$${CXXFLAGS} }$(UNRAR_NG_ANDROID_CXXFLAGS)"; \
	export PATH="$${HOME}/.cargo/bin:$${HOME}/.rustup/toolchains/stable-aarch64-apple-darwin/bin:$${PATH}"; \
	mkdir -p $(JNILIBS_DIR)/arm64-v8a $(JNILIBS_DIR)/armeabi-v7a $(ANDROID_LINK_SHIMS); \
	cd rust && \
	RUSTFLAGS="$${RUSTFLAGS:+$${RUSTFLAGS} }$(ANDROID_16K_RUSTFLAGS) $(ANDROID_CXX_RUNTIME_RUSTFLAGS) -Lnative=$(ANDROID_LINK_SHIMS)" \
	CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$(ANDROID_NDK_TOOLCHAIN_BIN)/aarch64-linux-android$(ANDROID_RUST_API_LEVEL)-clang" \
	CC_aarch64_linux_android="$(ANDROID_NDK_TOOLCHAIN_BIN)/aarch64-linux-android$(ANDROID_RUST_API_LEVEL)-clang" \
	CXX_aarch64_linux_android="$(ANDROID_NDK_TOOLCHAIN_BIN)/aarch64-linux-android$(ANDROID_RUST_API_LEVEL)-clang++" \
	AR_aarch64_linux_android="$(ANDROID_NDK_TOOLCHAIN_BIN)/llvm-ar" \
	cargo build --target aarch64-linux-android --release && \
	RUSTFLAGS="$${RUSTFLAGS:+$${RUSTFLAGS} }$(ANDROID_16K_RUSTFLAGS) $(ANDROID_CXX_RUNTIME_RUSTFLAGS) -Lnative=$(ANDROID_LINK_SHIMS)" \
	CARGO_TARGET_ARMV7_LINUX_ANDROIDEABI_LINKER="$(ANDROID_NDK_TOOLCHAIN_BIN)/armv7a-linux-androideabi$(ANDROID_RUST_API_LEVEL)-clang" \
	CC_armv7_linux_androideabi="$(ANDROID_NDK_TOOLCHAIN_BIN)/armv7a-linux-androideabi$(ANDROID_RUST_API_LEVEL)-clang" \
	CXX_armv7_linux_androideabi="$(ANDROID_NDK_TOOLCHAIN_BIN)/armv7a-linux-androideabi$(ANDROID_RUST_API_LEVEL)-clang++" \
	AR_armv7_linux_androideabi="$(ANDROID_NDK_TOOLCHAIN_BIN)/llvm-ar" \
	cargo build --target armv7-linux-androideabi --release
	cp rust/target/aarch64-linux-android/release/libglibusta_core.so $(JNILIBS_DIR)/arm64-v8a/
	cp rust/target/armv7-linux-androideabi/release/libglibusta_core.so $(JNILIBS_DIR)/armeabi-v7a/
	cp $(ANDROID_ARM64_LIBCXX_SHARED) $(JNILIBS_DIR)/arm64-v8a/
	cp $(ANDROID_ARMV7_LIBCXX_SHARED) $(JNILIBS_DIR)/armeabi-v7a/
	@$(PRINT_OK) "Android Rust libraries built and copied to $(JNILIBS_DIR)"

.PHONY: check-android-16k
check-android-16k: ## Verify arm64 native libraries in APK/AAB for 16 KiB page compatibility (ARTIFACT=path)
	@test -n "$(ARTIFACT)" || { $(PRINT_ERROR) "Set ARTIFACT to a release APK or AAB"; exit 1; }
	$(ANDROID_16K_CHECK) --scan-page-size-assumptions rust/src "$(ARTIFACT)"

.PHONY: rust-build-check
rust-build-check: require-rust ## Verify Rust code compiles
	@$(PRINT_STEP) "Verifying Rust compilation"
	$(CARGO_CHECK)
	@$(PRINT_OK) "Rust compilation verified"

.PHONY: pdfium
pdfium: ## Download and verify PDFium binaries (v152.0.7934.0) from GitHub release with Sigstore attestation
	@$(PRINT_STEP) "Downloading PDFium binaries"
	@$(SCRIPTS_DIR)/download-pdfium.sh

.PHONY: rhvoice
rhvoice: ## Build the RHVoice speech library for Android and macOS from pinned sources
	@$(PRINT_STEP) "Building RHVoice"
	@$(SCRIPTS_DIR)/build-rhvoice.sh

.PHONY: rust-sync-version
rust-sync-version: ## Sync Rust crate version with pubspec.yaml
	@$(PRINT_STEP) "Syncing Rust version from pubspec.yaml"
	@CARGO_VER=$$($(PYTHON) -c "import re; \
		v=re.search(r'version:\s*(.+)', open('pubspec.yaml').read()).group(1).strip(); \
		ver=v.split('+')[0]; print(ver)"); \
	perl -pi -e "s/^version = .*/version = \"$$CARGO_VER\"/" rust/Cargo.toml; \
	perl -0pi -e "s/(name = \"glibusta_core\"\nversion = )\"[^\"]*\"/\$$1\"$$CARGO_VER\"/" rust/Cargo.lock; \
	echo "  Rust version: $$CARGO_VER"

.PHONY: bump
bump: require-python ## Bump PATCH version (SemVer): 0.1.5+3 → 0.1.6+4
	@$(PRINT_STEP) "Bumping patch version"
	@NEW_VER=$$($(PYTHON) $(SCRIPTS_DIR)/bump_version.py); \
	echo "  $$NEW_VER"
	@$(MAKE) rust-sync-version

.PHONY: bump-minor
bump-minor: require-python ## Bump MINOR version (SemVer): 0.1.5+3 → 0.2.0+4
	@$(PRINT_STEP) "Bumping minor version"
	@NEW_VER=$$($(PYTHON) $(SCRIPTS_DIR)/bump_version.py --minor); \
	echo "  $$NEW_VER"
	@$(MAKE) rust-sync-version

.PHONY: bump-major
bump-major: require-python ## Bump MAJOR version (SemVer): 0.1.5+3 → 1.0.0+4
	@$(PRINT_STEP) "Bumping major version"
	@NEW_VER=$$($(PYTHON) $(SCRIPTS_DIR)/bump_version.py --major); \
	echo "  $$NEW_VER"
	@$(MAKE) rust-sync-version

.PHONY: bump-build
bump-build: require-python ## Bump build number only: 0.1.5+3 → 0.1.5+4
	@$(PRINT_STEP) "Bumping build number"
	@NEW_VER=$$($(PYTHON) $(SCRIPTS_DIR)/bump_version.py --build); \
	echo "  $$NEW_VER"
	@$(MAKE) rust-sync-version

.PHONY: subset-fonts
subset-fonts: ## Subset newly added fonts before committing them (Cyrillic + Latin + punctuation only)
	@$(PRINT_STEP) "Subsetting fonts (fonttools)"
	@$(PYTHON_TOOLS_VENV)/bin/python $(SCRIPTS_DIR)/subset_fonts.py

.PHONY: clean-artifacts
clean-artifacts: ## Remove generated release artifacts
	@$(PRINT_STEP) "Cleaning release artifacts"
	rm -rf "$(DIST_DIR)"

.PHONY: clean-intermediate
clean-intermediate: ## Remove what a release build leaves behind, keep dist/ and the desktop Rust library
	@$(PRINT_STEP) "Removing intermediate build files"
	rm -rf "$(BUILD_DIR)" android/.gradle android/build android/app/build
	rm -rf .dart_tool/flutter_build .dart_tool/hooks_runner
	rm -rf rust/target/aarch64-linux-android rust/target/armv7-linux-androideabi

.PHONY: clean-build
clean-build: clean-intermediate ## Remove all build files and caches of the project, keep dist/
	rm -rf rust/target coverage .dart_tool .flutter-plugins-dependencies
	rm -rf macos/Pods macos/Flutter/ephemeral
	$(FLUTTER) pub get

.PHONY: clean-all
clean-all: clean-build clean-artifacts ## Remove everything: build files, caches and dist/
	@$(PRINT_OK) "All cleaned"

.PHONY: prepare-artifacts
prepare-artifacts: require-python ## Create release artifact directory
	@mkdir -p "$(DIST_DIR)"

.PHONY: android-available
android-available: ## Verify Android platform files exist
	@test -d android || { $(PRINT_ERROR) "Android platform directory is missing"; exit 1; }

.PHONY: macos-available
macos-available: ## Verify macOS platform files exist
	@test -d macos || { $(PRINT_ERROR) "macOS platform directory is missing"; exit 1; }

# Runs the given steps, then removes the intermediate files, also when a step fails:
# only dist/ stays on the disk.
define RELEASE_BUILD
	@status=0; \
	for step in $(1); do $(MAKE) $$step || { status=$$?; break; }; done; \
	$(MAKE) clean-intermediate || status=$$?; \
	[ $$status -ne 0 ] || $(MAKE) artifacts; \
	exit $$status
endef

.PHONY: build-android-apk
build-android-apk: ## Build one signed APK for all processors
	$(call RELEASE_BUILD,_release-prepare _android-prepare _android-apk)

.PHONY: build-android-apk-split
build-android-apk-split: ## Build signed APKs, one per processor (smaller)
	$(call RELEASE_BUILD,_release-prepare _android-prepare _android-apk-split)

.PHONY: build-android-aab
build-android-aab: ## Build signed Android release App Bundle
	$(call RELEASE_BUILD,_release-prepare _android-prepare _android-aab)

.PHONY: build-android
build-android: ## Build all signed Android artifacts
	$(call RELEASE_BUILD,_release-prepare _android-prepare _android-apk _android-apk-split _android-aab)

.PHONY: _release-prepare
_release-prepare: require-flutter clean-artifacts prepare-artifacts bump-build

.PHONY: _android-prepare
_android-prepare: android-available sign-android rust-build-android

# Without the symbols a crash report of an obfuscated build cannot be read.
.PHONY: _android-symbols
_android-symbols:
	tar -czf "$(DIST_DIR)/$(APP_NAME)-$(APP_ARTIFACT_VERSION)-android-symbols.tar.gz" -C "$(DEBUG_INFO_ANDROID)" .

.PHONY: _android-apk
_android-apk:
	@$(PRINT_STEP) "Building signed Android APK $(APP_ARTIFACT_VERSION)"
	$(FLUTTER_BUILD_APK)
	cp "$(ANDROID_APK_SOURCE)" "$(ANDROID_APK_ARTIFACT)"
	$(ANDROID_16K_CHECK) --scan-page-size-assumptions rust/src "$(ANDROID_APK_ARTIFACT)"
	@$(MAKE) _android-symbols

.PHONY: _android-apk-split
_android-apk-split:
	@$(PRINT_STEP) "Building split Android APKs $(APP_ARTIFACT_VERSION)"
	$(FLUTTER_BUILD_APK_SPLIT)
	@set -e; for abi in arm64-v8a armeabi-v7a; do \
		cp "$(ANDROID_APK_SPLIT_DIR)/app-$$abi-release.apk" "$(DIST_DIR)/$(APP_NAME)-$(APP_ARTIFACT_VERSION)-$$abi.apk"; \
	done
	$(ANDROID_16K_CHECK) --scan-page-size-assumptions rust/src "$(DIST_DIR)/$(APP_NAME)-$(APP_ARTIFACT_VERSION)-arm64-v8a.apk"
	@$(MAKE) _android-symbols

.PHONY: _android-aab
_android-aab:
	@$(PRINT_STEP) "Building signed Android App Bundle $(APP_ARTIFACT_VERSION)"
	$(FLUTTER_BUILD_AAB)
	cp "$(ANDROID_AAB_SOURCE)" "$(ANDROID_AAB_ARTIFACT)"
	$(ANDROID_16K_CHECK) --scan-page-size-assumptions rust/src "$(ANDROID_AAB_ARTIFACT)"
	@$(MAKE) _android-symbols

.PHONY: sign-macos
sign-macos: macos-available ## Sign macOS app bundle with MACOS_CODESIGN_IDENTITY + entitlements
	@$(call REQUIRE_TOOL,$(CODESIGN))
	@test -d "$(MACOS_APP_SOURCE)" || { $(PRINT_ERROR) "macOS app not found: $(MACOS_APP_SOURCE)"; exit 1; }
	@test -f "$(MACOS_ENTITLEMENTS)" || { $(PRINT_ERROR) "Entitlements not found: $(MACOS_ENTITLEMENTS)"; exit 1; }
	@$(PRINT_STEP) "Signing macOS app with identity '$(MACOS_CODESIGN_IDENTITY)'"
	$(CODESIGN) --force --deep $(MACOS_CODESIGN_OPTIONS) \
		--entitlements "$(MACOS_ENTITLEMENTS)" \
		--sign "$(MACOS_CODESIGN_IDENTITY)" "$(MACOS_APP_SOURCE)"
	@$(PRINT_OK) "macOS app signed"

.PHONY: verify-macos
verify-macos: macos-available ## Verify macOS app signature
	@$(call REQUIRE_TOOL,$(CODESIGN))
	@$(call REQUIRE_TOOL,spctl)
	@test -d "$(MACOS_APP_SOURCE)" || { $(PRINT_ERROR) "macOS app not found: $(MACOS_APP_SOURCE)"; exit 1; }
	@$(PRINT_STEP) "Verifying macOS app signature"
	$(CODESIGN) --verify --deep --strict --verbose=2 "$(MACOS_APP_SOURCE)"
	@$(PRINT_STEP) "Assessing macOS app with Gatekeeper"
	-spctl -a -vvv "$(MACOS_APP_SOURCE)" 2>&1 || $(PRINT_WARN) "Gatekeeper rejected (self-signed cert is normal)"
	@$(PRINT_OK) "macOS signature verified"

.PHONY: build-macos
build-macos: ## Build signed macOS DMG
	$(call RELEASE_BUILD,_release-prepare _macos-dmg checksums release-notes)

.PHONY: _macos-dmg
_macos-dmg: macos-available
	@$(call REQUIRE_TOOL,hdiutil)
	@$(PRINT_STEP) "Building macOS release $(APP_ARTIFACT_VERSION)"
	$(FLUTTER_BUILD_MACOS)
	$(MAKE) sign-macos
	$(MAKE) verify-macos
	@$(PRINT_STEP) "Creating DMG with Applications symlink"
	rm -rf "$(MACOS_DMG_STAGING)"
	mkdir -p "$(MACOS_DMG_STAGING)"
	cp -R "$(MACOS_APP_SOURCE)" "$(MACOS_DMG_STAGING)/"
	ln -s /Applications "$(MACOS_DMG_STAGING)/Applications"
	hdiutil create -volname "$(PROJECT_NAME)" \
		-srcfolder "$(MACOS_DMG_STAGING)" \
		-ov -format UDZO "$(MACOS_DMG_ARTIFACT)"
	$(CODESIGN) --force --sign "$(MACOS_CODESIGN_IDENTITY)" "$(MACOS_DMG_ARTIFACT)"
	tar -czf "$(DIST_DIR)/$(APP_NAME)-$(APP_ARTIFACT_VERSION)-macos-symbols.tar.gz" -C "$(DEBUG_INFO_MACOS)" .

.PHONY: checksums
checksums: ## Generate per-file .sha256/.sha384/.sha512 + unified checksums.txt for all dist/releases artifacts
	@$(PRINT_STEP) "Generating checksums for release artifacts"
	@test -d "$(DIST_DIR)" || { $(PRINT_ERROR) "No artifacts in $(DIST_DIR)"; exit 1; }
	@> "$(DIST_DIR)/checksums.txt"
	@for f in $(DIST_DIR)/*; do \
		[ -f "$$f" ] || continue; \
		fname=$$(basename "$$f"); \
		case "$$fname" in checksums.txt|*.sha*) continue;; esac; \
		sha256sum "$$f" 2>/dev/null | cut -d' ' -f1 > "$$f.sha256"; \
		sha384sum "$$f" 2>/dev/null | cut -d' ' -f1 > "$$f.sha384"; \
		sha512sum "$$f" 2>/dev/null | cut -d' ' -f1 > "$$f.sha512"; \
		(cd "$(DIST_DIR)" && sha256sum "$$fname" >> checksums.txt); \
		echo "  $$fname"; \
	done
	@$(PRINT_OK) "Checksums written to $(DIST_DIR)/checksums.txt"

.PHONY: release-notes
release-notes: ## Write the notes of this version: its part of CHANGELOG.md and the checksums
	@notes="$(DIST_DIR)/RELEASE_NOTES_$(APP_ARTIFACT_VERSION).md"; \
	awk -v head="## [$(firstword $(subst +, ,$(APP_VERSION)))]" \
		'index($$0, "## [") == 1 || /^\[.*\]: / { on = index($$0, head) == 1; next } on' CHANGELOG.md > "$$notes"; \
	printf '\n### SHA-256\n\n```text\n%s\n```\n' "$$(cat "$(DIST_DIR)/checksums.txt")" >> "$$notes"; \
	$(PRINT_OK) "Release notes: $$notes"

.PHONY: build-all
build-all: ## Build all release artifacts (split APKs + AAB + macOS DMG + checksums + notes)
	$(call RELEASE_BUILD,_release-prepare _android-prepare _android-apk-split _android-aab _macos-dmg checksums release-notes)

.PHONY: changelog
changelog: ## Write CHANGELOG.md from the commits (CHANGELOG_TAG=v1.2.3 names the unreleased ones)
	@$(call REQUIRE_TOOL,$(GIT_CLIFF))
	$(GIT_CLIFF) $(CHANGELOG_BASE)..HEAD $(if $(CHANGELOG_TAG),--tag $(CHANGELOG_TAG)) --output CHANGELOG.md

# The tag appears on GitHub last, together with the files that were really built.
.PHONY: release
release: ## Release main: version and changelog from the commits, build, commit, tag, GitHub release
	@$(call REQUIRE_TOOL,$(GIT_CLIFF))
	@$(call REQUIRE_TOOL,gh)
	@test "$$(git branch --show-current)" = main || { $(PRINT_ERROR) "Releases are made from main"; exit 1; }
	@git diff --quiet HEAD || { $(PRINT_ERROR) "Commit or drop the local changes first"; exit 1; }
	@git fetch --quiet --tags origin main
	@test "$$(git rev-parse HEAD)" = "$$(git rev-parse FETCH_HEAD)" || { $(PRINT_ERROR) "main differs from origin/main"; exit 1; }
	@tag="$$($(GIT_CLIFF) --bumped-version)"; \
	test -n "$$tag" || { $(PRINT_ERROR) "No version from git-cliff"; exit 1; }; \
	if git rev-parse --quiet --verify "refs/tags/$$tag" >/dev/null; then \
		$(PRINT_OK) "Nothing to release after $$tag"; \
	else \
		$(MAKE) release-prepare RELEASE_TAG="$$tag" && \
		$(MAKE) release-build && \
		$(MAKE) release-publish RELEASE_TAG="$$tag"; \
	fi

.PHONY: release-prepare
release-prepare: require-python ## Set the version and write the changelog of RELEASE_TAG=v1.2.3
	@test -n "$(RELEASE_TAG)" || { $(PRINT_ERROR) "Set RELEASE_TAG"; exit 1; }
	@$(PYTHON) $(SCRIPTS_DIR)/bump_version.py --set "$(patsubst v%,%,$(RELEASE_TAG))"
	@$(MAKE) rust-sync-version
	@$(MAKE) changelog CHANGELOG_TAG="$(RELEASE_TAG)"

.PHONY: release-build
release-build: require-flutter ## Build what a GitHub release has, without touching the version
	$(call RELEASE_BUILD,clean-artifacts prepare-artifacts _android-prepare _android-apk-split _macos-dmg checksums release-notes)

# The draft comes before the tag: gh refuses a tag that is here but not on GitHub.
.PHONY: release-publish
release-publish:
	@test -n "$(RELEASE_TAG)" || { $(PRINT_ERROR) "Set RELEASE_TAG"; exit 1; }
	git add $(RELEASE_FILES)
	git commit -m "[RELEASE] - $(RELEASE_TAG);" -- $(RELEASE_FILES)
	gh release create "$(RELEASE_TAG)" --draft --title "$(RELEASE_TAG)" \
		--notes-file "$(DIST_DIR)/RELEASE_NOTES_$(APP_ARTIFACT_VERSION).md" \
		$(DIST_DIR)/*.apk $(DIST_DIR)/*.dmg $(DIST_DIR)/*.tar.gz $(DIST_DIR)/checksums.txt && \
	git tag -a "$(RELEASE_TAG)" -m "Glibusta $(patsubst v%,%,$(RELEASE_TAG))" && \
	git push --atomic origin HEAD:main "$(RELEASE_TAG)" || { gh release delete "$(RELEASE_TAG)" --yes; exit 1; }
	gh release edit "$(RELEASE_TAG)" --draft=false --latest
	@$(PRINT_OK) "$(RELEASE_TAG) is released"

.PHONY: artifacts
artifacts: ## List generated release artifacts
	@$(PRINT_HEADER) "Release artifacts"
	@if [ -d "$(DIST_DIR)" ]; then \
		find "$(DIST_DIR)" -maxdepth 1 -type f -print | sort; \
	else \
		$(PRINT_WARN) "No artifacts directory yet: $(DIST_DIR)"; \
	fi

endif
