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
sleep() {
  printf 'wait\n' >> "$LOG"
  if [ "$(grep -c '^wait$' "$LOG")" -ge "${WAIT_COUNT:-1}" ]; then touch "$READY_FILE"; fi
}
fm_pilot_send() { printf 'send %s %s\n' "$1" "$2" >> "$LOG"; return "$SEND_RC"; }

for backend in tmux orca herdr rex; do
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

# A first turn longer than the old readiness timeout must still deliver once.
: > "$LOG"
rm -f "$READY_FILE"
SEND_RC=0
WAIT_COUNT=4
export FM_PILOT_READY_TIMEOUT=0
out=$(fm_pilot_invoke grill-me tmux pane claude pilot "$TMP_ROOT" label 2>&1); rc=$?
unset FM_PILOT_READY_TIMEOUT WAIT_COUNT
[ "$(grep -c '^wait$' "$LOG")" = 4 ] || fail 'long first turn was not exercised'
[ "$rc" -eq 0 ] || fail "long first turn prevented delivery: $out"
[ "$(grep -c '^send pilot /mattpocock-skills:grill-me$' "$LOG")" = 1 ] || fail 'long first turn did not deliver exactly once'
pass 'pilot delivers once after a long initial turn'

: > "$LOG"
fm_busy_classify_live() { printf 'dead endpoint'; }
out=$(fm_pilot_invoke grill-me tmux pane claude pilot "$TMP_ROOT" label 2>&1); rc=$?
[ "$rc" -ne 0 ] || fail 'a dead pilot reported successful delivery'
assert_contains "$out" 'exited before its approach skill could be invoked' 'dead pilot lacked a diagnostic'
! grep -q '^send ' "$LOG" || fail 'dead pilot received a send attempt'
pass 'pilot reports an undeliverable approach when the endpoint exits'

# agy pilots: grill-me only, read from the rendered status row.
# shellcheck source=bin/fm-busy-lib.sh
. "$ROOT/bin/fm-busy-lib.sh"
FRAMES="$TMP_ROOT/frames"
ERR="$TMP_ROOT/err"
fm_busy_classify_live() { printf 'unknown agy-regex'; }
# Each read consumes the next scripted pane; the last one repeats.
fm_backend_rendered_capture() {
  local frame
  frame=$(head -1 "$FRAMES")
  [ "$(wc -l < "$FRAMES")" -le 1 ] || sed -i.bak 1d "$FRAMES"
  printf 'read %s\n' "$frame" >> "$LOG"
  case "$frame" in
    busy) printf '> \n----\nesc to cancel                 Gemini 4 Neon\n' ;;
    idle) printf '> \n----\n? for shortcuts               Gemini 4 Neon\n' ;;
    echoed) printf '? for shortcuts\nline\nline\nline\n' ;;
    *) printf 'shell\n$ \n' ;;
  esac
}
sleep() { :; }
script_frames() { printf '%s\n' "$@" > "$FRAMES"; : > "$LOG"; }
AGY_COMMAND='/grill-me Begin the shaping session your launch brief describes.'

for backend in tmux rex; do
  script_frames busy idle idle busy idle idle idle busy
  SEND_RC=0
  fm_pilot_invoke grill-me "$backend" pane agy pilot "$TMP_ROOT" label || fail "agy $backend invocation failed"
  expected=$(printf 'read %s\n' busy idle idle busy idle idle idle; printf 'send pilot %s' "$AGY_COMMAND")
  [ "$(cat "$LOG")" = "$expected" ] || fail "agy $backend did not wait for a settled idle row before sending /grill-me: $(cat "$LOG")"
done
pass 'agy pilot types the built-in /grill-me only after the idle row holds'

# fm-send cannot read agy's bare composer everywhere; a started turn confirms.
script_frames idle idle idle idle busy
SEND_RC=1
fm_pilot_invoke grill-me rex pane agy pilot "$TMP_ROOT" label 2> "$ERR" || fail "a started turn did not confirm the submission: $(cat "$ERR")"
assert_contains "$(cat "$ERR")" 'needs no retry' 'a turn-confirmed submission did not say so'
assert_not_contains "$(cat "$ERR")" 'error:' 'a confirmed submission was reported as an error'
[ "$(grep -c '^send ' "$LOG")" = 1 ] || fail 'a confirmed submission was retyped'
pass 'agy pilot confirms a submission by the turn it starts'

script_frames idle
SEND_RC=1
out=$(FM_PILOT_AGY_CONFIRM_POLLS=3 fm_pilot_invoke grill-me rex pane agy pilot "$TMP_ROOT" label 2>&1); rc=$?
[ "$rc" = 1 ] || fail "an agy submission that starts no turn must fail, got $rc"
assert_contains "$out" 'not confirmed' 'unconfirmed agy submission lacked a diagnostic'
[ "$(grep -c '^send ' "$LOG")" = 1 ] || fail 'unconfirmed agy submission was retried'
pass 'agy pilot reports a submission that starts no turn'

# The idle token counts only on the pinned status row, never in scrollback.
script_frames echoed
SEND_RC=0
out=$(FM_PILOT_AGY_UNREADABLE_POLLS=4 fm_pilot_invoke grill-me tmux pane agy pilot "$TMP_ROOT" label 2>&1); rc=$?
[ "$rc" -ne 0 ] || fail 'a pane with no status row was treated as ready'
assert_contains "$out" 'neither the busy nor the idle status row' 'unreadable agy pane lacked a diagnostic'
! grep -q '^send ' "$LOG" || fail 'an unreadable agy pane received a send attempt'
pass 'agy pilot fails loudly when neither status row is readable'

script_frames idle
fm_busy_classify_live() { printf 'dead endpoint'; }
out=$(fm_pilot_invoke grill-me tmux pane agy pilot "$TMP_ROOT" label 2>&1); rc=$?
[ "$rc" -ne 0 ] || fail 'a dead agy pilot reported successful delivery'
assert_contains "$out" 'exited before its approach skill could be invoked' 'dead agy pilot lacked a diagnostic'
! grep -q '^send ' "$LOG" || fail 'dead agy pilot received a send attempt'
pass 'agy pilot reports an endpoint that exits before the command'

for approach in grill-with-docs wayfinder; do
  : > "$LOG"
  out=$(fm_pilot_invoke "$approach" tmux pane agy pilot "$TMP_ROOT" label 2>&1); rc=$?
  [ "$rc" -ne 0 ] || fail "agy accepted $approach"
  assert_contains "$out" 'agy pilot supports only the grill-me approach' "agy $approach refusal lacked a reason"
  [ ! -s "$LOG" ] || fail "agy $approach attempted delivery"
done
for backend in herdr orca zellij; do
  out=$(fm_pilot_validate grill-me agy 0 "$backend" 2>&1); rc=$?
  [ "$rc" -ne 0 ] || fail "agy pilot accepted unverified backend $backend"
  assert_contains "$out" "unsupported on backend $backend for agy" "agy $backend refusal lacked a reason"
done
out=$(fm_pilot_validate grill-me agy 1 tmux 2>&1); rc=$?
[ "$rc" -ne 0 ] || fail 'agy pilot accepted a raw launch command'
assert_contains "$out" 'not a raw launch command' 'agy raw launch refusal lacked a reason'
out=$(fm_pilot_validate grill-me codex 0 tmux 2>&1); rc=$?
[ "$rc" -ne 0 ] || fail 'a pilot accepted codex'
assert_contains "$out" 'requires the standard claude or agy harness' 'unsupported harness lacked a reason'
pass 'agy pilot refuses unsupported approaches, backends, raw launches, and harnesses'
