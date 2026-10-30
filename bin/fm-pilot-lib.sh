#!/usr/bin/env bash
# Pilot launch: validate the recorded approach and submit it after the initial
# Claude brief turn finishes. fm-send owns typed submission and its verdict.

fm_pilot_validate() { # <approach> <harness> <raw-launch> <backend>
  case "$1" in
    grill-with-docs|grill-me|wayfinder) ;;
    *) echo "error: pilot brief must record exactly one valid Pilot approach line" >&2; return 1 ;;
  esac
  if [ "$2" != claude ] || [ "$3" -ne 0 ]; then
    echo "error: pilot skill invocation requires the standard claude harness" >&2
    return 1
  fi
  case "$4" in
    tmux|orca|herdr) ;;
    *) echo "error: pilot skill invocation is unsupported on backend $4" >&2; return 1 ;;
  esac
}

fm_pilot_send() { # <id> <slash-command>
  FM_HOME="$FM_HOME" FM_STATE_OVERRIDE="$STATE" FM_CONFIG_OVERRIDE="$CONFIG" \
    "$SCRIPT_DIR/fm-send.sh" "$1" "$2"
}

fm_pilot_invoke() { # <approach> <backend> <target> <harness> <id> <state> <label>
  local approach=$1 backend=$2 target=$3 harness=$4 id=$5 state=$6 label=$7
  local timeout deadline verdict event send_rc
  fm_pilot_validate "$approach" "$harness" 0 "$backend" || return 1
  timeout=${FM_PILOT_READY_TIMEOUT:-180}
  case "$timeout" in
    ''|*[!0-9]*) echo "error: FM_PILOT_READY_TIMEOUT must be a nonnegative integer" >&2; return 1 ;;
  esac
  deadline=$(( $(date +%s) + timeout ))
  while :; do
    verdict=$(fm_busy_classify_live "$backend" "$target" "$harness" "$id" "$state" "$label")
    case "$verdict" in
      'idle claude-hook')
        event=$(fm_busy_record_read "$state" "$id" || true)
        case "$event" in
          'idle claude-hook stop '*) break ;;
          'idle claude-hook stop-failure '*|'idle claude-hook session-end '*)
            echo "error: pilot $id initial turn ended unsuccessfully ($event); task record retained" >&2
            return 1 ;;
        esac ;;
      dead*) echo "error: pilot $id exited before its approach skill could be invoked; task record retained" >&2; return 1 ;;
    esac
    if [ "$(date +%s)" -ge "$deadline" ]; then
      echo "error: pilot $id did not finish its initial brief turn ($verdict); task record retained, inspect $target before invoking the skill" >&2
      return 1
    fi
    sleep 1
  done
  send_rc=0
  fm_pilot_send "$id" "/mattpocock-skills:$approach" || send_rc=$?
  if [ "$send_rc" -ne 0 ]; then
    echo "error: pilot $id approach invocation was not confirmed (fm-send exit $send_rc); task record retained, inspect $target before any retry" >&2
    return "$send_rc"
  fi
}
