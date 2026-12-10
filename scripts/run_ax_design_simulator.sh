#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

simulator_name='TimeFit AX Design Comparison'
runtime='com.apple.CoreSimulator.SimRuntime.iOS-18-1'
device_type='com.apple.CoreSimulator.SimDeviceType.iPhone-14'
app_path='build/ios/iphonesimulator/Runner.app'
bundle_id='dev.timefit.bootstrap.timefitNative.staging'

device_id="$(xcrun simctl list devices available --json | python3 -c '
import json
import sys

name, runtime, device_type = sys.argv[1:]
devices = json.load(sys.stdin)["devices"].get(runtime, [])
matches = [d["udid"] for d in devices
           if d["name"] == name and d.get("deviceTypeIdentifier") == device_type]
if len(matches) > 1:
    sys.exit(f"같은 이름의 검수용 시뮬레이터가 여러 대 있습니다: {name}")
print(matches[0] if matches else "")
' "$simulator_name" "$runtime" "$device_type")"

if [[ -z "$device_id" ]]; then
  device_id="$(xcrun simctl create "$simulator_name" "$device_type" "$runtime")"
fi

export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
fvm flutter pub get --enforce-lockfile
fvm flutter build ios --debug --simulator --no-codesign --no-pub \
  --flavor staging --target lib/main_staging.dart

if [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app_path/Info.plist")" != "$bundle_id" ]]; then
  printf '스테이징 앱 번들을 확인하지 못했습니다.\n' >&2
  exit 1
fi

xcrun simctl bootstatus "$device_id" -b
xcrun simctl install "$device_id" "$app_path"
xcrun simctl launch --terminate-running-process "$device_id" "$bundle_id"
open -a Simulator --args -CurrentDeviceUDID "$device_id"
