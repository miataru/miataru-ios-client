#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=./_simulator-common.sh
source "$SCRIPT_DIR/_simulator-common.sh"

usage() {
  echo "Usage: ./scripts/simulator.sh {boot|shutdown|status|measure} [test|screenshot-iphone|screenshot-ipad]"
}

action="${1:-}"
case "$action" in
  --help|-h) usage; exit 0 ;;
  boot|shutdown|status|measure) ;;
  *) usage >&2; exit 2 ;;
esac

case "${2:-test}" in
  test)
    name="$TEST_SIMULATOR_NAME"
    device_type="$TEST_SIMULATOR_DEVICE_TYPE"
    ;;
  screenshot-iphone|screenshot-ipad)
    index=0
    if [[ "$2" == screenshot-ipad ]]; then index=1; fi
    IFS='|' read -r model device_type <<< "${screenshot_device_specs[$index]}"
    name="$SCREENSHOT_SIMULATOR_PREFIX$model"
    ;;
  *) usage >&2; exit 2 ;;
esac

require_simslim
case "$action" in
  boot)
    lock_simulator_workflow
    udid="$(ensure_simulator "$name" "$device_type")"
    prepare_simulator "$udid"
    ;;
  shutdown|status|measure)
    if [[ "$action" == shutdown ]]; then lock_simulator_workflow; fi
    udid="$(find_simulator_udid "$name")"
    if [[ -z "$udid" ]]; then
      echo "Simulator '$name' is missing. Run ./scripts/restore-test-simulators.sh." >&2
      exit 1
    fi
    "$SIMSLIM" "$action" "$udid"
    ;;
esac
