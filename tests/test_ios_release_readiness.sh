#!/usr/bin/env bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IOS_ROOT="$PROJECT_ROOT/app-ios/GeoLensAI"

assert_contains() {
    local file="$1"
    local text="$2"

    if ! rg --fixed-strings --quiet "$text" "$file"; then
        echo "Missing release copy in ${file#$PROJECT_ROOT/}: $text" >&2
        exit 1
    fi
}

assert_absent() {
    local file="$1"
    local text="$2"

    if rg --fixed-strings --quiet "$text" "$file"; then
        echo "Developer-facing copy remains in ${file#$PROJECT_ROOT/}: $text" >&2
        exit 1
    fi
}

assert_contains "$IOS_ROOT/Screens/Home/HomeView.swift" 'Text("Start Scan")'
assert_contains "$IOS_ROOT/Screens/Capture/CaptureView.swift" 'title: "Analyze Photo"'
assert_contains "$IOS_ROOT/Screens/Capture/CaptureView.swift" 'Label("Choose from Photos"'
assert_contains "$IOS_ROOT/Screens/AIResult/AIWorkbenchView.swift" 'title: "Run Analysis"'
assert_contains "$IOS_ROOT/Screens/AIResult/AIResultView.swift" 'PrimaryActionLabel(title: "Save Sample"'
assert_contains "$IOS_ROOT/Screens/Samples/NewSampleView.swift" 'PrimaryButton(title: "Save Sample"'
assert_contains "$IOS_ROOT/Screens/Samples/NewSampleView.swift" 'is now available in Saved Samples.'
assert_contains "$IOS_ROOT/Screens/Samples/SamplesListView.swift" 'title: "No saved samples yet"'
assert_contains "$IOS_ROOT/Screens/Reports/ReportsDashboardView.swift" 'message: "Analyze a photo to create your first report."'
assert_contains "$IOS_ROOT/Screens/AIResult/AIWorkbenchView.swift" 'title: "No photo to analyze"'
assert_contains "$IOS_ROOT/Screens/AIResult/AIResultView.swift" 'title: "No photo to analyze"'

assert_absent "$IOS_ROOT/Screens/Capture/CaptureView.swift" 'MockData.samples'
assert_absent "$IOS_ROOT/Screens/Settings/SettingsView.swift" 'Demo workspace'
assert_absent "$IOS_ROOT/Screens/Settings/SettingsView.swift" 'PDF metadata stub'
assert_absent "$IOS_ROOT/Screens/Samples/NewSampleView.swift" 'syncing is added'
assert_absent "$IOS_ROOT/Screens/Samples/NewSampleView.swift" 'Field queue'
assert_absent "$IOS_ROOT/Screens/Samples/NewSampleView.swift" 'Keep Sample'

PHOTO_SECTION_LINE="$(rg --line-number --fixed-strings 'title: "What the Photo Shows"' "$IOS_ROOT/Screens/Reports/AIReportView.swift" | cut -d: -f1)"
ACTION_SECTION_LINE="$(rg --line-number --fixed-strings 'title: "What to Do Next"' "$IOS_ROOT/Screens/Reports/AIReportView.swift" | cut -d: -f1)"
REASONING_SECTION_LINE="$(rg --line-number --fixed-strings 'title: "How AI Reached This"' "$IOS_ROOT/Screens/Reports/AIReportView.swift" | cut -d: -f1)"

if ! (( PHOTO_SECTION_LINE < ACTION_SECTION_LINE && ACTION_SECTION_LINE < REASONING_SECTION_LINE )); then
    echo "AI report sections are not in first-reader order." >&2
    exit 1
fi

assert_contains "$IOS_ROOT/Info.plist" 'GeoLens AI uses the camera to photograph rock samples for analysis.'
assert_contains "$IOS_ROOT/Info.plist" 'Choose rock or microscope photos from your library for analysis.'
assert_contains "$PROJECT_ROOT/app-ios/GeoLensAI.Release.xcconfig" 'GEOLENS_BACKEND_URL = https:/$()/geolens-ai.onrender.com'
assert_contains "$PROJECT_ROOT/app-ios/GeoLensAI.Release.xcconfig" 'GEOLENS_APPLE_SIGN_IN_ENABLED = YES'
assert_contains "$PROJECT_ROOT/app-ios/GeoLensAI/Config/AppConfiguration.swift" 'URL(string: "https://geolens-ai.onrender.com")!'
assert_contains "$PROJECT_ROOT/app-ios/GeoLensAI/Services/AccountSession.swift" 'UIApplication.shared.connectedScenes'

echo "Validated first-time copy, recovery navigation, empty states, report order, and release permission text."
