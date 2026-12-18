#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

PROJECT_PATH="${PROJECT_PATH:-$REPO_ROOT/miataru.xcodeproj}"
SCHEME="${SCHEME:-miataru}"
CONFIGURATION="${CONFIGURATION:-Debug}"
TEST_OUTPUT="${TEST_OUTPUT:-summary}"
TEST_LOG_DIR="${TEST_LOG_DIR:-$REPO_ROOT/artifacts/test-logs}"
TEST_SUMMARY_MAX_LINES="${TEST_SUMMARY_MAX_LINES:-200}"
TEST_DERIVED_DATA_PATH="${TEST_DERIVED_DATA_PATH:-$REPO_ROOT/artifacts/DerivedData}"

# shellcheck source=./_simulator-common.sh
source "$SCRIPT_DIR/_simulator-common.sh"

resolve_test_udid() {
  if [[ -z "${TEST_DESTINATION:-}" ]]; then
    ensure_simulator "$TEST_SIMULATOR_NAME" "$TEST_SIMULATOR_DEVICE_TYPE"
    return
  fi

  local prefix="platform=iOS Simulator,id="
  local udid=""
  if [[ "$TEST_DESTINATION" == "$prefix"* && -n "${TEST_DESTINATION#"$prefix"}" ]]; then
    udid="$(find_simulator_udid "$TEST_SIMULATOR_NAME" "${TEST_DESTINATION#"$prefix"}")" || return
  fi
  if [[ -z "$udid" ]]; then
    echo "TEST_DESTINATION must identify '$TEST_SIMULATOR_NAME' as platform=iOS Simulator,id=<UDID>." >&2
    return 2
  fi
  printf '%s\n' "$udid"
}

sanitize_log_label() {
  local label="$1"
  printf "%s" "$label" | tr -cs '[:alnum:]_.-' '_'
}

test_log_path() {
  local only_testing="${1:-all}"
  local timestamp
  local scheme_label
  local test_label

  timestamp="$(date +"%Y%m%d-%H%M%S")"
  scheme_label="$(sanitize_log_label "$SCHEME")"
  test_label="$(sanitize_log_label "${only_testing:-all}")"

  printf "%s/%s-%s-%s.log" "$TEST_LOG_DIR" "$timestamp" "$scheme_label" "$test_label"
}

filter_xcodebuild_summary() {
  awk -v max="$TEST_SUMMARY_MAX_LINES" '
    function emit(line) {
      if (count < max) {
        print line
      }
      count++
    }

    /Failing tests:/ {
      emit($0)
      failing_tests = 1
      failing_lines = 20
      next
    }

    failing_tests && failing_lines > 0 && /^[[:space:]]+/ {
      emit($0)
      failing_lines--
      next
    }

    failing_tests {
      failing_tests = 0
    }

    /xcodebuild: error/ ||
    /(^|[^[:alpha:]])error:/ ||
    /(^|[^[:alpha:]])warning:/ ||
    /TEST FAILED/ ||
    /TEST SUCCEEDED/ ||
    /Testing failed/ ||
    /Test Suite .* failed/ ||
    /Test Case .* failed/ ||
    /Executed [0-9]+ tests?/ ||
    /Test run with [0-9]+ tests?/ ||
    /Suite .* failed/ ||
    /Test .* failed after/ ||
    /Issue recorded/ ||
    /The following build commands failed/ ||
    /\*\* TEST (FAILED|SUCCEEDED) \*\*/ ||
    /\*\* BUILD (FAILED|SUCCEEDED) \*\*/ {
      emit($0)
      next
    }

    END {
      if (count > max) {
        printf "... %d additional focused log lines omitted. See full log.\n", count - max
      }
    }
  '
}

focused_line_count() {
  local log_file="$1"

  awk '
    /Failing tests:/ ||
    /xcodebuild: error/ ||
    /(^|[^[:alpha:]])error:/ ||
    /(^|[^[:alpha:]])warning:/ ||
    /TEST FAILED/ ||
    /TEST SUCCEEDED/ ||
    /Testing failed/ ||
    /Test Suite .* failed/ ||
    /Test Case .* failed/ ||
    /Executed [0-9]+ tests?/ ||
    /Test run with [0-9]+ tests?/ ||
    /Suite .* failed/ ||
    /Test .* failed after/ ||
    /Issue recorded/ ||
    /The following build commands failed/ ||
    /\*\* TEST (FAILED|SUCCEEDED) \*\*/ ||
    /\*\* BUILD (FAILED|SUCCEEDED) \*\*/ {
      count++
    }

    END {
      print count + 0
    }
  ' "$log_file"
}

has_explicit_only_testing() {
  local arg

  for arg in "$@"; do
    if [[ "$arg" == "-only-testing" || "$arg" == -only-testing:* ]]; then
      return 0
    fi
  done

  return 1
}

run_xcodebuild_test() {
  local only_testing="$1"
  shift

  case "$TEST_OUTPUT" in
    full)
      echo "  output: full"
      xcodebuild test "$@"
      ;;
    summary)
      local errexit_was_set
      local log_file
      local status
      local matches

      errexit_was_set=0
      case "$-" in
        *e*) errexit_was_set=1 ;;
      esac

      mkdir -p "$TEST_LOG_DIR"
      log_file="$(test_log_path "$only_testing")"

      echo "  output: summary"
      echo "  full log: $log_file"
      echo "Focused xcodebuild output:"

      set +e
      xcodebuild test "$@" 2>&1 | tee "$log_file" | filter_xcodebuild_summary
      status="${PIPESTATUS[0]}"
      if [[ "$errexit_was_set" == "1" ]]; then
        set -e
      else
        set +e
      fi

      echo "xcodebuild exit code: $status"

      if [[ "$status" -ne 0 ]]; then
        matches="$(focused_line_count "$log_file")"
        if [[ "$matches" == "0" ]]; then
          echo "No focused diagnostics matched the summary filter."
        fi
        echo "Full log: $log_file"
        echo "Next focused diagnostics:"
        echo "  rg -n \"error:|warning:|TEST FAILED|Testing failed|Failing tests|Executed\" \"$log_file\""
        echo "  tail -n 120 \"$log_file\""
      fi

      return "$status"
      ;;
    *)
      echo "Unknown TEST_OUTPUT '$TEST_OUTPUT'. Use 'summary' or 'full'." >&2
      return 2
      ;;
  esac
}

run_tests() {
  local only_testing="${1:-}"
  shift || true

  local arg
  for arg in "$@"; do
    case "$arg" in
      -destination|-destination=*)
        echo "Use TEST_DESTINATION to select the dedicated simulator by UDID." >&2
        return 2
        ;;
    esac
  done

  require_simslim
  lock_simulator_workflow
  python3 "$SCRIPT_DIR/verify-metadata.py"
  local udid destination
  udid="$(resolve_test_udid)"
  destination="platform=iOS Simulator,id=$udid"
  prepare_simulator "$udid"

  local args=(
    -project "$PROJECT_PATH"
    -scheme "$SCHEME"
    -configuration "$CONFIGURATION"
    -destination "$destination"
    -derivedDataPath "$TEST_DERIVED_DATA_PATH"
  )

  if [[ -n "$only_testing" ]] && ! has_explicit_only_testing "$@"; then
    args+=("-only-testing:$only_testing")
  fi

  if [[ -n "${RESULT_BUNDLE_PATH:-}" ]]; then
    args+=(-resultBundlePath "$RESULT_BUNDLE_PATH")
  fi

  if [[ -n "${TEST_COLLECT_DIAGNOSTICS:-}" ]]; then
    case "$TEST_COLLECT_DIAGNOSTICS" in
      on-failure|never) args+=(-collect-test-diagnostics "$TEST_COLLECT_DIAGNOSTICS") ;;
      *) echo "Unknown TEST_COLLECT_DIAGNOSTICS '$TEST_COLLECT_DIAGNOSTICS'." >&2; return 2 ;;
    esac
  fi

  echo "Running xcodebuild test"
  echo "  project: $PROJECT_PATH"
  echo "  scheme: $SCHEME"
  echo "  config: $CONFIGURATION"
  echo "  destination: $destination"
  if [[ -n "$only_testing" ]] && ! has_explicit_only_testing "$@"; then
    echo "  only-testing: $only_testing"
  elif has_explicit_only_testing "$@"; then
    echo "  only-testing: explicit argument"
  fi

  run_xcodebuild_test "$only_testing" "${args[@]}" "$@" -parallel-testing-enabled NO
}
