#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
project="$root/apps/native/HowlSpool.xcodeproj"
build="$root/DerivedData"
mode="${1:-run}"
scheme=(-project "$project" -scheme HowlSpool -destination "platform=macOS,arch=$(uname -m)")

case "$mode" in
  test)
    exec xcodebuild "${scheme[@]}" -derivedDataPath "$build/Tests" \
      HOWLSPOOL_APP_BUNDLE_ID=com.mrdemonwolf.howlspool.testhost \
      CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= ENABLE_HARDENED_RUNTIME=NO test
    ;;
  run|build|package|--debug|--logs|--telemetry|--verify) ;;
  *)
    printf 'Usage: %s [run|build|test|package|--debug|--logs|--telemetry|--verify]\n' "$0" >&2
    exit 2
    ;;
esac

products="$build"
if [[ "$mode" == package ]]; then products="$build/Package"; fi
app="$products/Build/Products/Release/HowlSpool.app"
binary="$app/Contents/MacOS/HowlSpool"

running_checkout_pids() {
  ps -axo pid=,comm= | awk -v binary="$binary" '{
    pid=$1
    sub(/^[[:space:]]*[0-9]+[[:space:]]+/, "")
    if ($0 == binary) print pid
  }'
}

xcodebuild "${scheme[@]}" -configuration Release -derivedDataPath "$products" \
  -quiet OTHER_CODE_SIGN_FLAGS=--timestamp=none build
codesign --verify --deep --strict "$app"

case "$mode" in
  build)
    printf '%s\n' "$app"
    ;;
  package)
    archive="$build/HowlSpool-Local.zip"
    ditto -c -k --sequesterRsrc --keepParent "$app" "$archive"
    printf '%s\n' "$archive"
    ;;
  --debug)
    exec lldb -- "$binary"
    ;;
  *)
    # Only restart the process from this checkout.
    pids="$(running_checkout_pids)"
    if [[ -n "$pids" ]]; then
      while IFS= read -r pid; do kill "$pid" 2>/dev/null || true; done <<< "$pids"
    fi
    /usr/bin/open -n "$app"
    case "$mode" in
      --logs) exec /usr/bin/log stream --info --style compact --predicate 'process == "HowlSpool"' ;;
      --telemetry) exec /usr/bin/log stream --info --style compact --predicate 'subsystem == "com.mrdemonwolf.howlspool"' ;;
      --verify)
        for _ in {1..5}; do
          sleep 1
          if [[ -n "$(running_checkout_pids)" ]]; then exit 0; fi
        done
        printf 'HowlSpool did not start from %s\n' "$app" >&2
        exit 1
        ;;
    esac
    ;;
esac
