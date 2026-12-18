#!/usr/bin/env bash

TEST_LOCK_PATH="${TEST_LOCK_PATH:-$REPO_ROOT/artifacts/xcode-test.lock}"
SIMSLIM="${SIMSLIM:-simslim}"
SIMSLIM_PROFILE="$SCRIPT_DIR/simslim-profile.json"

TEST_SIMULATOR_NAME="${TEST_SIMULATOR_NAME:-miataru Tests - iPhone 16}"
TEST_SIMULATOR_DEVICE_TYPE="${TEST_SIMULATOR_DEVICE_TYPE:-com.apple.CoreSimulator.SimDeviceType.iPhone-16}"
SCREENSHOT_SIMULATOR_PREFIX="${SCREENSHOT_SIMULATOR_PREFIX:-miataru Screenshots - }"
screenshot_device_specs=(
  "iPhone 16 Pro Max|com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro-Max"
  "iPad Pro 13-inch (M5)|com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch-M5-12GB"
)

require_simslim() {
  if ! command -v "$SIMSLIM" >/dev/null 2>&1; then
    echo "Install simslim 0.17.0 or newer (brew install mobai-app/tap/simslim), or set SIMSLIM to its executable." >&2
    return 127
  fi
}

lock_simulator_workflow() {
  mkdir -p "$(dirname "$TEST_LOCK_PATH")"
  # Keep the lock for the lifetime of the calling script, including Xcode.
  exec 9>>"$TEST_LOCK_PATH"
  lockf -t 0 9
}

find_simulator_udid() {
  local name="$1"
  local udid="${2:-}"
  xcrun simctl list devices available --json | jq -r --arg name "$name" --arg udid "$udid" '
    first(.devices | to_entries[] | select(.key | startswith("com.apple.CoreSimulator.SimRuntime.iOS-"))
      | .value[] | select(.name == $name and ($udid == "" or .udid == ($udid | ascii_upcase))) | .udid) // empty
  '
}

ensure_simulator() {
  local name="$1"
  local device_type="$2"
  local udid runtime
  udid="$(find_simulator_udid "$name")" || return
  if [[ -n "$udid" ]]; then
    printf '%s\n' "$udid"
    return
  fi

  runtime="${IOS_RUNTIME_ID:-}"
  if [[ -z "$runtime" ]]; then
    runtime="$(xcrun simctl list runtimes available --json | jq -r '
      [.runtimes[] | select(.isAvailable and (.identifier | startswith("com.apple.CoreSimulator.SimRuntime.iOS-")))]
      | max_by(.version | split(".") | map(tonumber)) | .identifier // empty
    ')" || return
  fi
  if [[ -z "$runtime" ]]; then
    echo "Unable to find an available iOS simulator runtime." >&2
    return 1
  fi
  echo "Creating simulator: $name ($device_type, $runtime)" >&2
  xcrun simctl create "$name" "$device_type" "$runtime"
}

prepare_simulator() {
  local udid="$1"
  "$SIMSLIM" on "$udid" --profile "$SIMSLIM_PROFILE"
  "$SIMSLIM" verify "$udid" --profile "$SIMSLIM_PROFILE"
}
