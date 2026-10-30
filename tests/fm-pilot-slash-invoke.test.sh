#!/usr/bin/env bash
# Pilot delivery runs against fake readiness and typed-send boundaries.
set -u
# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=bin/fm-pilot-lib.sh
. "$ROOT/bin/fm-pilot-lib.sh"
TMP_ROOT=$(fm_test_tmproot fm-pilot-slash)
LOG="$TMP_ROOT/log"
READY_FILE="$TMP_ROOT/ready"
SEND_RC=0
fm_busy_classify_live() {
  printf 'readiness\n' >> "$LOG"
  if [ -e "$READY_FILE" ]; then printf 'idle claude-hook'; else printf 'busy claude-hook'; fi
}
fm_busy_record_read() { printf 'idle claude-hook stop 2'; }
sleep() { printf 'wait\n' >> "$LOG"; touch "$READY_FILE"; }
fm_pilot_send() { printf 'send %s %s\n' "$1" "$2" >> "$LOG"; return "$SEND_RC"; }

for backend in tmux orca herdr; do
  for approach in grill-with-docs grill-me wayfinder; do
    : > "$LOG"
    rm -f "$READY_FILE"
    fm_pilot_invoke "$approach" "$backend" pane claude pilot "$TMP_ROOT" label || fail "$backend $approach failed"
    expected=$(printf 'readiness\nwait\nreadiness\nsend pilot /mattpocock-skills:%s' "$approach")
    [ "$(cat "$LOG")" = "$expected" ] || fail "$backend $approach sent before readiness or sent incorrect text"
  done
done
pass 'pilot sends each native approach command only after readiness on supported backends'

: > "$LOG"
SEND_RC=3
out=$(fm_pilot_invoke grill-me tmux pane claude pilot "$TMP_ROOT" label 2>&1); rc=$?
[ "$rc" = 3 ] || fail "unconfirmed submission must fail with its verdict"
assert_contains "$out" 'not confirmed' 'unconfirmed submission lacked a diagnostic'
[ "$(grep -c '^send ' "$LOG")" = 1 ] || fail 'unconfirmed submission was retried'
pass 'pilot reports an unconfirmed submission without retrying'

: > "$LOG"
out=$(fm_pilot_invoke grill-me unsupported pane claude pilot "$TMP_ROOT" label 2>&1); rc=$?
[ "$rc" -ne 0 ] || fail 'unsupported backend succeeded'
assert_contains "$out" 'unsupported on backend unsupported' 'unsupported backend lacked a reason'
[ ! -s "$LOG" ] || fail 'unsupported backend attempted delivery'
pass 'pilot refuses an unsupported backend before delivery'

: > "$LOG"
rm -f "$READY_FILE"
FM_PILOT_READY_TIMEOUT=0
out=$(fm_pilot_invoke grill-me tmux pane claude pilot "$TMP_ROOT" label 2>&1); rc=$?
unset FM_PILOT_READY_TIMEOUT
[ "$rc" -ne 0 ] || fail 'pilot launched its skill before the initial turn finished'
assert_contains "$out" 'did not finish its initial brief turn' 'readiness timeout lacked a diagnostic'
! grep -q '^send ' "$LOG" || fail 'readiness timeout sent a command'
pass 'pilot refuses delivery when readiness cannot be confirmed'
