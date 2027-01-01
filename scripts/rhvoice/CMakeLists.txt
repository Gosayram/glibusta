# Builds the RHVoice speech synthesizer as one library with its C API (RHVoice.h).
# Without MAGE and the package client, as its authors do for Android: LGPL 2.1 or later.
cmake_minimum_required(VERSION 3.22)
project(rhvoice C CXX)

set(src "${RHVOICE_SOURCE}/src")
set(CMAKE_CXX_STANDARD 11)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

file(GLOB sources "${src}/core/*.cpp" "${src}/hts_engine/*.c" "${src}/lib/lib.cpp")
# Included by other sources.
list(FILTER sources EXCLUDE REGEX "/(unidata|emoji_data)\\.cpp$")

# The sources include both; everything they set is given below, as for Android.
file(WRITE "${CMAKE_BINARY_DIR}/include/config.h" "")
file(WRITE "${CMAKE_BINARY_DIR}/include/core/config.h" "")

file(GLOB boost "${RHVOICE_SOURCE}/external/libs/boost/libs/*/include")
add_library(RHVoice SHARED ${sources})
target_include_directories(RHVoice PRIVATE
  "${CMAKE_BINARY_DIR}/include" "${src}/include" "${src}/hts_engine"
  "${src}/third-party/utf8" "${src}/third-party/rapidxml" ${boost})
target_compile_definitions(RHVoice PRIVATE HTS_EMBEDDED PACKAGE="RHVoice"
  VERSION="1.19" DATA_PATH="" CONFIG_PATH="" ENABLE_SONIC=0 ENABLE_PKG=0
  MAX_VOLUME=MAX_MAX_VOLUME DEFAULT_PUNCTUATION_MODE=RHVoice_punctuation_some MAX_RATE=3)
# Only the C API is visible, the rest that it does not use is thrown away.
target_compile_options(RHVoice PRIVATE -ffunction-sections -fdata-sections -w)
if(APPLE)
  target_link_options(RHVoice PRIVATE "-Wl,-exported_symbol,_RHVoice_*" -Wl,-dead_strip)
else()
  file(WRITE "${CMAKE_BINARY_DIR}/api.map" "{ global: RHVoice_*; local: *; };")
  target_link_options(RHVoice PRIVATE "-Wl,--version-script=${CMAKE_BINARY_DIR}/api.map"
    -Wl,--gc-sections -Wl,-z,max-page-size=16384 -s)
endif()
