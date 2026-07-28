#!/usr/bin/env bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_BINARY="$(mktemp "${TMPDIR:-/tmp}/geolens-failure-tests.XXXXXX")"
MODULE_CACHE="$(mktemp -d "${TMPDIR:-/tmp}/geolens-swift-cache.XXXXXX")"
trap 'rm -f "$TEST_BINARY"; rm -rf "$MODULE_CACHE"' EXIT

swiftc \
  -module-cache-path "$MODULE_CACHE" \
  "$PROJECT_ROOT/app-ios/GeoLensAI/Networking/APIError.swift" \
  "$PROJECT_ROOT/app-ios/GeoLensAI/Networking/APIEndpoint.swift" \
  "$PROJECT_ROOT/app-ios/GeoLensAI/Networking/AsyncTimeout.swift" \
  "$PROJECT_ROOT/app-ios/GeoLensAI/Networking/FailurePresentation.swift" \
  "$PROJECT_ROOT/tests/FailurePresentationTests.swift" \
  -o "$TEST_BINARY"

"$TEST_BINARY"
