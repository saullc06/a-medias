#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
command -v xcodegen >/dev/null || brew install xcodegen
xcodegen generate
device=$(xcrun simctl list devices available -j | python3 -c '
import sys,json
devices=json.load(sys.stdin)["devices"]
print(next(d["udid"] for runtime, group in reversed(list(devices.items())) if "iOS" in runtime for d in group if d["name"].startswith("iPhone")))')
xcodebuild -project AMedias.xcodeproj -scheme AMedias -destination "platform=iOS Simulator,id=$device" -parallel-testing-enabled NO -resultBundlePath "Tests-$(date +%s).xcresult" test
