#!/bin/sh
# Xcode build phase: builds the Rust core and puts it into the app, which does not
# start without it.
# shortcut: only for the processor of this Mac; build both and join them with lipo
# when Intel Macs need the release.
set -eu

export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
# Apart from rust/target: Xcode settings would rebuild it for the tests each time.
target="$PROJECT_DIR/../build/macos/rust"
cargo build --locked --release --manifest-path "$PROJECT_DIR/../rust/Cargo.toml" --target-dir "$target"

library="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH/libglibusta_core.dylib"
mkdir -p "$(dirname "$library")"
cp -f "$target/release/libglibusta_core.dylib" "$library"
install_name_tool -id @rpath/libglibusta_core.dylib "$library"
codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$library"

# The RHVoice voices for reading aloud.
rhvoice="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH/libRHVoice.dylib"
cp -f "$PROJECT_DIR/Libraries/libRHVoice.dylib" "$rhvoice"
codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$rhvoice"
