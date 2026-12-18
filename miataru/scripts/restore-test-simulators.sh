#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=./_simulator-common.sh
source "$SCRIPT_DIR/_simulator-common.sh"

case "${1:-}" in
  --help|-h)
    echo "Usage: ./scripts/restore-test-simulators.sh"
    echo "Creates missing Miataru simulators. Set IOS_RUNTIME_ID to select the runtime for new devices."
    exit 0
    ;;
  "") ;;
  *) echo "Unknown option: $1" >&2; exit 2 ;;
esac

lock_simulator_workflow
udid="$(ensure_simulator "$TEST_SIMULATOR_NAME" "$TEST_SIMULATOR_DEVICE_TYPE")"
printf '%s (%s)\n' "$TEST_SIMULATOR_NAME" "$udid"
for spec in "${screenshot_device_specs[@]}"; do
  IFS='|' read -r model device_type <<< "$spec"
  name="$SCREENSHOT_SIMULATOR_PREFIX$model"
  udid="$(ensure_simulator "$name" "$device_type")"
  printf '%s (%s)\n' "$name" "$udid"
done
