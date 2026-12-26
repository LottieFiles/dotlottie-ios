#!/bin/bash
#
# Prepares DotLottiePlayer.xcframework for CocoaPods distribution: re-packaged
# from the SPM xcframework with the watchOS slices removed (CocoaPods
# integration doesn't need them).
#
# Output lands in Sources/DotLottieCore/cocoapods/.

set -euo pipefail

ROOT="Sources/DotLottieCore"
COCOAPODS_DIR="$ROOT/cocoapods"

# ---------------------------------------------------------------------------
# DotLottiePlayer — drop the watchOS slices.
# ---------------------------------------------------------------------------
rm -rf "$COCOAPODS_DIR/DotLottiePlayer.xcframework"
xcodebuild -create-xcframework \
    -framework "$ROOT/DotLottiePlayer.xcframework/ios-arm64/DotLottiePlayer.framework" \
    -framework "$ROOT/DotLottiePlayer.xcframework/ios-arm64_x86_64-simulator/DotLottiePlayer.framework" \
    -framework "$ROOT/DotLottiePlayer.xcframework/ios-arm64_x86_64-maccatalyst/DotLottiePlayer.framework" \
    -framework "$ROOT/DotLottiePlayer.xcframework/macos-arm64_x86_64/DotLottiePlayer.framework" \
    -framework "$ROOT/DotLottiePlayer.xcframework/tvos-arm64/DotLottiePlayer.framework" \
    -framework "$ROOT/DotLottiePlayer.xcframework/tvos-arm64-simulator/DotLottiePlayer.framework" \
    -framework "$ROOT/DotLottiePlayer.xcframework/xros-arm64/DotLottiePlayer.framework" \
    -framework "$ROOT/DotLottiePlayer.xcframework/xros-arm64-simulator/DotLottiePlayer.framework" \
    -output "$COCOAPODS_DIR/DotLottiePlayer.xcframework"
