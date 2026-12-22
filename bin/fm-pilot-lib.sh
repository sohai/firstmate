#!/usr/bin/env bash
# Pilot launch: validate the recorded approach and submit it after the initial
# brief turn finishes. fm-send owns typed submission and its verdict.
#
# Two harnesses run a pilot:
#   claude  any approach, as the Matt Pocock plugin skill
#           /mattpocock-skills:<approach>; the initial turn's end is the owned
#           Stop hook.
#   agy     grill-me only, as Antigravity's built-in /grill-me. The command
#           must be typed into the running TUI: carried on --prompt-interactive,
#           agy 1.5.21 never injects the grill directive. agy has no turn hook,
#           so both the initial turn's end and the submission are read from its
#           rendered status row (docs/verification/agy.md "Pilot invocation").
#
# Sourcing is side-effect free. fm_pilot_invoke additionally needs
# fm-backend.sh and fm-busy-lib.sh sourced by the caller.

fm_pilot_validate_approach() { # <approach> <harness>
  case "$1" in
    grill-with-docs|grill-me|wayfinder) ;;
    *) echo "error: pilot brief must record exactly one valid Pilot approach line" >&2; return 1 ;;
  esac
  case "$2" in
    claude) return 0 ;;
    agy)
      [ "$1" = grill-me ] && return 0
      echo "error: an agy pilot supports only the grill-me approach (Antigravity's built-in /grill-me); $1 needs Matt Pocock's Claude plugin and has no verified agy equivalent, so use grill-me or run this pilot on claude" >&2
      return 1 ;;
    *)
      echo "error: pilot skill invocation requires the standard claude or agy harness (got '$2')" >&2
      return 1 ;;
  esac
}

fm_pilot_validate() { # <approach> <harness> <raw-launch> <backend>
  fm_pilot_validate_approach "$1" "$2" || return 1
  if [ "$3" -ne 0 ]; then
    echo "error: pilot skill invocation requires the standard $2 launch, not a raw launch command" >&2
    return 1
  fi
  case "$2:$4" in
    claude:tmux|claude:orca|claude:herdr|claude:rex|agy:tmux|agy:rex) ;;
    agy:*) echo "error: pilot skill invocation is unsupported on backend $4 for agy (verified on tmux and rex)" >&2; return 1 ;;
    *) echo "error: pilot skill invocation is unsupported on backend $4" >&2; return 1 ;;
  esac
}

# The harness a pilot brief was scaffolded for. bin/fm-brief.sh records the
# line only for a non-claude pilot, so its absence means claude.
fm_pilot_brief_harness() { # <brief>
  local recorded
  recorded=$(sed -n 's/^Pilot harness: //p' "$1")
  printf '%s' "${recorded:-claude}"
}

fm_pilot_command() { # <approach> <harness>
  case "$2" in
    agy) printf '/grill-me Begin the shaping session your launch brief describes.' ;;
    *) printf '/mattpocock-skills:%s' "$1" ;;
  esac
}

fm_pilot_send() { # <id> <slash-command>
  # shellcheck disable=SC2153 # STATE and CONFIG are set by the sourcing fm-spawn.sh.
  FM_HOME="$FM_HOME" FM_STATE_OVERRIDE="$STATE" FM_CONFIG_OVERRIDE="$CONFIG" \
    "$SCRIPT_DIR/fm-send.sh" "$1" "$2"
}

fm_pilot_wait_claude() { # <backend> <target> <harness> <id> <state> <label>
  local backend=$1 target=$2 harness=$3 id=$4 state=$5 label=$6
  local verdict event
  while :; do
    verdict=$(fm_busy_classify_live "$backend" "$target" "$harness" "$id" "$state" "$label")
    case "$verdict" in
      'idle claude-hook')
        event=$(fm_busy_record_read "$state" "$id" || true)
        case "$event" in
          'idle claude-hook stop '*) return 0 ;;
          'idle claude-hook stop-failure '*|'idle claude-hook session-end '*)
            echo "error: pilot $id initial turn ended unsuccessfully ($event); task record retained" >&2
            return 1 ;;
        esac ;;
      dead*) echo "error: pilot $id exited before its approach skill could be invoked; task record retained" >&2; return 1 ;;
    esac
    sleep 1
  done
}

# One read of an agy pane: busy, idle, or unreadable (neither status row).
fm_pilot_agy_pane_state() { # <backend> <target> <label>
  local pane
  pane=$(fm_backend_rendered_capture "$1" "$2" 40 "$3" 2>/dev/null) || pane=
  if printf '%s\n' "$pane" | fm_busy_agy_tail_busy; then
    printf 'busy'
  elif printf '%s\n' "$pane" | fm_busy_agy_tail_idle; then
    printf 'idle'
  else
    printf 'unreadable'
  fi
}

# Wait without a limit while the initial turn runs. The idle row must hold for
# consecutive reads so a repaint between tool calls never passes as the turn's
# end. A pane showing neither status row is bounded instead, so a changed agy
# surface fails loudly rather than hanging the spawn.
fm_pilot_wait_agy() { # <backend> <target> <harness> <id> <state> <label>
  local backend=$1 target=$2 harness=$3 id=$4 state=$5 label=$6
  local idle=0 unreadable=0 max_unreadable=${FM_PILOT_AGY_UNREADABLE_POLLS:-120}
  while :; do
    case "$(fm_busy_classify_live "$backend" "$target" "$harness" "$id" "$state" "$label")" in
      dead*) echo "error: pilot $id exited before its approach skill could be invoked; task record retained" >&2; return 1 ;;
    esac
    case "$(fm_pilot_agy_pane_state "$backend" "$target" "$label")" in
      idle) idle=$((idle + 1)); unreadable=0 ;;
      busy) idle=0; unreadable=0 ;;
      *) idle=0; unreadable=$((unreadable + 1)) ;;
    esac
    [ "$idle" -lt 3 ] || return 0
    if [ "$unreadable" -ge "$max_unreadable" ]; then
      echo "error: pilot $id: the agy pane showed neither the busy nor the idle status row for $unreadable reads (agy $(agy --version 2>/dev/null | head -1)); /grill-me was not sent and the task record is retained" >&2
      return 1
    fi
    sleep 1
  done
}

# fm-send cannot confirm an agy submission on every backend (its bare `>`
# composer reads unknown), so after a pane proven idle, a turn that starts is
# equally positive proof the typed command landed. Never retypes.
fm_pilot_agy_turn_started() { # <backend> <target> <label>
  local i=0 max=${FM_PILOT_AGY_CONFIRM_POLLS:-20}
  while [ "$i" -lt "$max" ]; do
    [ "$(fm_pilot_agy_pane_state "$1" "$2" "$3")" != busy ] || return 0
    sleep 1
    i=$((i + 1))
  done
  return 1
}

fm_pilot_invoke() { # <approach> <backend> <target> <harness> <id> <state> <label>
  local approach=$1 backend=$2 target=$3 harness=$4 id=$5 state=$6 label=$7
  local command send_rc
  fm_pilot_validate "$approach" "$harness" 0 "$backend" || return 1
  case "$harness" in
    agy) fm_pilot_wait_agy "$backend" "$target" "$harness" "$id" "$state" "$label" || return 1 ;;
    *) fm_pilot_wait_claude "$backend" "$target" "$harness" "$id" "$state" "$label" || return 1 ;;
  esac
  command=$(fm_pilot_command "$approach" "$harness")
  send_rc=0
  fm_pilot_send "$id" "$command" || send_rc=$?
  [ "$send_rc" -ne 0 ] || return 0
  if [ "$harness" = agy ] && fm_pilot_agy_turn_started "$backend" "$target" "$label"; then
    echo "notice: pilot $id: /grill-me landed, confirmed by the turn it started; fm-send's unconfirmed report above needs no retry" >&2
    return 0
  fi
  echo "error: pilot $id approach invocation was not confirmed (fm-send exit $send_rc); task record retained, inspect $target before any retry" >&2
  return "$send_rc"
}
