#!/usr/bin/env bash
# Builds libRHVoice for Android and, on a Mac, for macOS from the pinned sources.
# The results are committed, so this is needed only for a new version.
set -euo pipefail

readonly COMMIT=0bfd231900b47805304923da98904af1c4e984d9
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
ndk="${ANDROID_NDK_HOME:-$sdk/ndk/28.2.13676358}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

source="$work/source"
git init -q "$source"
git -C "$source" fetch -q --depth 1 https://github.com/RHVoice/RHVoice "$COMMIT"
git -C "$source" checkout -q FETCH_HEAD
git -C "$source" submodule update -q --init --depth 1 --jobs 8 external/libs/boost/libs

build() {
  local name="$1"
  shift
  cmake -S "$root/scripts/rhvoice" -B "$work/$name" \
    -DRHVOICE_SOURCE="$source" -DCMAKE_BUILD_TYPE=Release "$@" > /dev/null
  cmake --build "$work/$name" --parallel > /dev/null
}

for abi in arm64-v8a armeabi-v7a; do
  build "$abi" -DCMAKE_TOOLCHAIN_FILE="$ndk/build/cmake/android.toolchain.cmake" \
    -DANDROID_ABI="$abi" -DANDROID_PLATFORM=android-24 -DANDROID_STL=c++_static
  cp "$work/$abi/libRHVoice.so" "$root/android/app/src/main/jniLibs/$abi/"
done

if [[ "$(uname)" == Darwin ]]; then
  build macos "-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64" -DCMAKE_OSX_DEPLOYMENT_TARGET=12.0 \
    -DCMAKE_INSTALL_NAME_DIR=@rpath -DCMAKE_BUILD_WITH_INSTALL_NAME_DIR=ON
  cp "$work/macos/libRHVoice.dylib" "$root/macos/Libraries/"
fi
