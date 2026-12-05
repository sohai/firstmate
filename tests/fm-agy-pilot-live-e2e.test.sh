#!/usr/bin/env bash
# tests/fm-agy-pilot-live-e2e.test.sh - the live guard for the agy pilot launch
# (live-harness-optin family).
#
# The launch rests on vendor behaviour a stub cannot prove: agy's pinned busy
# and idle status rows, a typed /grill-me injecting Antigravity's built-in grill
# directive, and fm-send typing into agy's bare composer on each backend. This
# guard scaffolds a real pilot brief, launches the real agy with it on a private
# tmux server and a private Rex server (tests/rex-test-safety.sh), drives the
# real bin/fm-pilot-lib.sh and bin/fm-send.sh, and requires the directive in
# agy's own conversation record.
#
# Run explicitly with FM_AGY_PILOT_LIVE=1; it submits prompts under the signed-in
# agy account. FM_AGY_PILOT_LIVE_MODEL picks a model (default: agy's own). An
# absent backend is reported and skipped; a run that verified nothing fails.
set -u
# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
fm_live_gate opt-in FM_AGY_PILOT_LIVE agy git
unset TMUX TMUX_PANE ORCA_PANE_KEY ORCA_AGENT_PANE HERDR_ENV

VERSION=$(agy --version 2>/dev/null | head -1)
WORK=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/fm-agy-pilot.XXXXXX")" && pwd -P) || exit 1
TMUX_REAL=$(command -v tmux || true)
CHECKED=0
cleanup() {
  [ -z "$TMUX_REAL" ] || "$TMUX_REAL" -S "$WORK/tmux.sock" kill-server >/dev/null 2>&1 || true
  if command -v rex_test_cleanup >/dev/null 2>&1; then rex_test_cleanup; fi
  rm -rf "$WORK"
}
trap cleanup EXIT

# shellcheck source=bin/fm-backend.sh
. "$ROOT/bin/fm-backend.sh"
# shellcheck source=bin/fm-busy-lib.sh
. "$ROOT/bin/fm-busy-lib.sh"
# shellcheck source=bin/fm-dod-lib.sh
. "$ROOT/bin/fm-dod-lib.sh"
# shellcheck source=bin/fm-pilot-lib.sh
. "$ROOT/bin/fm-pilot-lib.sh"

wait_for() {  # <seconds> <command...>
  local left=$1
  shift
  while [ "$left" -gt 0 ]; do
    "$@" && return 0
    sleep 1
    left=$((left - 1))
  done
  return 1
}

# A linked worktree, a filled real scaffold, and the launch spawn builds for it.
prepare_case() {  # <id> <home>
  local id=$1 home=$2 brief model=
  CASE_WT="$WORK/$id-wt"
  mkdir -p "$home/data" "$home/state" "$home/config"
  fm_git_worktree "$WORK/$id-proj" "$CASE_WT" "wt-$id"
  FM_HOME="$home" FM_ROOT_OVERRIDE="$ROOT" "$ROOT/bin/fm-brief.sh" "$id" probe --pilot --approach grill-me --harness agy >/dev/null \
    || fail "agy $VERSION: could not scaffold the pilot brief"
  brief="$home/data/$id/brief.md"
  {
    fm_brief_worker_role "$home/state" "$id" "$ROOT" pilot
    sed -e 's/{TASK}/Grill me on how a toy greeting CLI should pick its language./' \
      -e 's/{FIRSTMATE_SPEC}/Shape the decision only; build nothing./' "$brief"
  } > "$home/data/$id/launch-brief.md"
  [ -z "${FM_AGY_PILOT_LIVE_MODEL:-}" ] || model="--model $(printf '%q' "$FM_AGY_PILOT_LIVE_MODEL")"
  CASE_LOG="$WORK/$id.agy.log"
  CASE_LAUNCH="$WORK/$id.launch.sh"
  cat > "$CASE_LAUNCH" <<SH
#!/usr/bin/env bash
cd '$CASE_WT' || exit 1
exec env -u CLAUDECODE -u PI_CODING_AGENT -u GROK_AGENT -u FM_PI_HARNESS -u ORCA_PANE_KEY -u ORCA_AGENT_PANE \\
  agy --settings '{"trustedWorkspaces":["$CASE_WT"]}' --log-file '$CASE_LOG' \\
  --prompt-interactive "\$('$ROOT/bin/fm-operational-input.sh' encode launch-brief < '$home/data/$id/launch-brief.md')" \\
  $model --effort low --dangerously-skip-permissions
SH
  chmod +x "$CASE_LAUNCH"
}

pane_busy() {  # <backend> <target> <label>
  [ "$(fm_pilot_agy_pane_state "$1" "$2" "$3")" = busy ]
}

grill_directive_recorded() {  # <agy-log>
  local conversation
  conversation=$(sed -n 's/.*Created conversation \([0-9a-f-]*\).*/\1/p' "$1" 2>/dev/null | head -1)
  [ -n "$conversation" ] || return 1
  cat "$HOME/.gemini/antigravity-cli/conversations/$conversation.db"* 2>/dev/null | grep -aq '<GRILL_ME>'
}

drive_pilot() {  # <backend> <target> <id> <home>
  local backend=$1 target=$2 id=$3 home=$4
  wait_for 90 pane_busy "$backend" "$target" "fm-$id" \
    || fail "agy $VERSION on $backend: the launch brief never started a turn"
  ! grill_directive_recorded "$CASE_LOG" \
    || fail "agy $VERSION on $backend: the grill directive was present before /grill-me was typed"
  # shellcheck disable=SC2034 # fm_pilot_send reads these.
  SCRIPT_DIR="$ROOT/bin" FM_HOME="$home" STATE="$home/state" CONFIG="$home/config"
  fm_pilot_invoke grill-me "$backend" "$target" agy "$id" "$home/state" "fm-$id" \
    || fail "agy $VERSION on $backend: the pilot invocation failed"
  wait_for 90 grill_directive_recorded "$CASE_LOG" \
    || fail "agy $VERSION on $backend: the typed /grill-me never injected the built-in grill directive"
  ! grep -q '^blocked' "$home/state/$id.status" 2>/dev/null \
    || fail "agy $VERSION on $backend: the pilot reported blocked: $(cat "$home/state/$id.status")"
  CHECKED=$((CHECKED + 1))
  pass "agy $VERSION on $backend: the pilot brief turn ends, /grill-me is typed, and the built-in grill directive lands"
}

if [ -n "$TMUX_REAL" ]; then
  id=agy-pilot-tmux
  home="$WORK/tmux-home"
  prepare_case "$id" "$home"
  mkdir -p "$WORK/bin"
  printf '#!/usr/bin/env bash\nexec %q -S %q -f /dev/null "$@"\n' "$TMUX_REAL" "$WORK/tmux.sock" > "$WORK/bin/tmux"
  chmod +x "$WORK/bin/tmux"
  (
    PATH="$WORK/bin:$PATH"
    tmux new-session -d -s fmtest -n "fm-$id" -x 160 -y 50 "$CASE_LAUNCH" || fail "could not start private tmux"
    fm_write_meta "$home/state/$id.meta" "window=fmtest:fm-$id" "endpoint_task_id=$id" "backend=tmux" \
      "harness=agy" "kind=pilot" "worktree=$CASE_WT" "project=$WORK/$id-proj"
    fm_backend_source tmux || fail "could not source the tmux adapter"
    drive_pilot tmux "fmtest:fm-$id" "$id" "$home"
  ) || exit 1
  CHECKED=$((CHECKED + 1))
else
  echo "# backend absent, not verified here: tmux"
fi

# shellcheck source=tests/rex-test-safety.sh
. "$ROOT/tests/rex-test-safety.sh"
rex_rc=0
rex_test_prepare || rex_rc=$?
if [ "$rex_rc" = 0 ]; then
  # The private server exits while it holds no session, so claim one first.
  pair=$(rex_test_new_session pilot) || fail "could not create the test's own fm-test- session"
  read -r _ main_block <<<"$pair"
  id=agy-pilot-rex
  home="$REX_TEST_WORK/home"
  prepare_case "$id" "$home"
  triple=$(TERM_PROGRAM=rex REX_BLOCK="$main_block" fm_backend_rex_create_task "fm-$id" "$CASE_WT") \
    || fail "could not create the private Rex task tab"
  read -r sid wid bid <<<"$triple"
  target=$(fm_backend_rex_target "$sid" "$bid")
  fm_write_meta "$home/state/$id.meta" "window=$target" "endpoint_task_id=$id" "backend=rex" \
    "rex_server=$REX_TEST_ENDPOINT" "rex_session_id=$sid" "rex_window_id=$wid" "rex_block_id=$bid" \
    "harness=agy" "kind=pilot" "worktree=$CASE_WT" "project=$WORK/$id-proj"
  fm_backend_rex_send_text_line "$target" "exec '$CASE_LAUNCH'" || fail "could not launch agy in the private Rex tab"
  drive_pilot rex "$target" "$id" "$home"
  rex_test_assert_isolated
elif [ "$rex_rc" != 1 ]; then
  fail "the private Rex server could not be prepared"
fi

[ "$CHECKED" -gt 0 ] || fail "no backend was verified; refusing a vacuous pass"
