#!/bin/bash
# Copy the widget into the test-bed config.
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$ROOT/config/widgets/LmStudio"
cp "$ROOT/widget/LmStudio/"*.qml "$ROOT/config/widgets/LmStudio/"
