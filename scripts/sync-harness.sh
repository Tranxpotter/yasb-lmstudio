#!/bin/bash
# Install the harness widget (LmStudioPopup.qml with fake data) into the test-bed config.
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$ROOT/config/widgets/LmStudioHarness"
cp "$ROOT/widget/LmStudio/LmStudioPopup.qml" "$ROOT/config/widgets/LmStudioHarness/"
cp "$ROOT/test/harness/LmStudioHarness.qml" "$ROOT/config/widgets/LmStudioHarness/"
