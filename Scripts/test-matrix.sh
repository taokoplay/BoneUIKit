#!/bin/bash
# 例：bash Scripts/test-matrix.sh /tmp/bone-matrix "$IOS18_ID" "$IOS26_ID" "$DUO_ID"
set -euo pipefail
if [ "$#" -lt 2 ]; then
    echo '用法：test-matrix.sh <新的结果目录> <模拟器 UDID> [更多 UDID]' >&2
    exit 2
fi
repo=$(cd "$(dirname "$0")/.." && pwd -P)
out=$1
shift
mkdir -p "$out"
out=$(cd "$out" && pwd -P)
if [ -e "$out/build.log" ]; then
    echo "请选择新的结果目录。已有 $out/build.log" >&2
    exit 2
fi
project="$repo/Examples/BoneUIKitDemo/BoneUIKitDemo.xcodeproj"
build="$out/DerivedData"
if ! xcodebuild build-for-testing -project "$project" -scheme BoneUIKitDemo \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath "$build" \
    -jobs 4 ARCHS=arm64 CODE_SIGNING_ALLOWED=NO >"$out/build.log" 2>&1; then
    tail -45 "$out/build.log" >&2
    exit 1
fi
run=$(find "$build/Build/Products" -name '*.xctestrun' -print -quit)
test -f "$run"
status=0
for device in "$@"; do
    bundle="$out/$device.xcresult"
    xcodebuild test-without-building -xctestrun "$run" -destination "platform=iOS Simulator,id=$device" \
        -parallel-testing-enabled NO -resultBundlePath "$bundle" >"$out/$device.log" 2>&1 || status=1
    xcrun xcresulttool get test-results summary --path "$bundle" --compact >"$out/$device.json" || status=1
    cat "$out/$device.json"
done
exit "$status"
