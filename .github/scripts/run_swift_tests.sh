#!/usr/bin/env bash
# Compiles and runs native Swift unit tests directly against production Supports/*.swift
# on macOS (CI or local Mac) without touching Xcode project.pbxproj.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP_BIN="$(mktemp -t tinyrecorder-core-tests)"
trap 'rm -f "$TMP_BIN"' EXIT

echo "Compiling TinyRecorder Swift core unit tests..."
swiftc \
  -parse-as-library \
  -O \
  -framework Foundation \
  -framework AppKit \
  -framework AVFoundation \
  -framework CoreImage \
  -framework CoreVideo \
  -framework CoreMedia \
  -framework ImageIO \
  -framework IOKit \
  -framework Metal \
  -framework UniformTypeIdentifiers \
  "$ROOT/TinyRecorder/Supports/DiskSpace.swift" \
  "$ROOT/TinyRecorder/Supports/SleepPreventer.swift" \
  "$ROOT/TinyRecorder/Supports/MediaExporter.swift" \
  "$ROOT/Tests/CoreLogicTests.swift" \
  -o "$TMP_BIN"

echo "Running TinyRecorder Swift core unit tests..."
"$TMP_BIN"
