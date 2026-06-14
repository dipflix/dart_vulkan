#!/usr/bin/env bash
# build_native.sh — build the native Vulkan bridge on Linux / macOS
# Prerequisites: CMake 3.21+, Vulkan SDK (with glslc), GCC/Clang, Git.
#   Linux : sudo apt install cmake libvulkan-dev libxcb1-dev vulkan-tools glslc
#   macOS : brew install cmake vulkan-headers molten-vk glslang
#
# Usage:
#   ./scripts/build_native.sh           # Release
#   ./scripts/build_native.sh --debug   # Debug

set -euo pipefail

CONFIG=Release
for arg in "$@"; do
  [[ "$arg" == "--debug" ]] && CONFIG=Debug
done

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/build"

echo "==> Configuring ($CONFIG)..."
cmake -S "$ROOT/native" -B "$BUILD" \
  -DCMAKE_BUILD_TYPE="$CONFIG" \
  "${@/--debug/}"

echo "==> Building..."
cmake --build "$BUILD" --config "$CONFIG" --parallel "$(nproc 2>/dev/null || sysctl -n hw.logicalcpu)"

echo ""
echo "Build complete."
echo "  Libraries : $ROOT/lib/native/"
echo "  Shaders   : $ROOT/assets/shaders/"
echo ""
echo "Run the demo with:"
echo "  dart run bin/dart_vulkan.dart"
