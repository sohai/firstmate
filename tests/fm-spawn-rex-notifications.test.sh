#!/usr/bin/env bash
# Behavior tests for the notification flags fm-spawn gives a worker on the Rex
# backend.
#
# Rex raises a desktop notification for any program that emits an explicit
# terminal notification, so only a pilot, the one worker the captain talks to
# directly, may keep that channel on.
# These tests drive the real spawn path against the stateful fake rex CLI and
# read back the staged launch command the pane would run, for every kind that
# can launch on each harness.
# A tmux spawn must stay byte-identical, which fm-spawn-dispatch-profile.test.sh
# pins with its exact launch assertions.
set -u

# shellcheck source=tests/fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/fixtures.sh"
# shellcheck source=tests/rex-fake-fixture.sh
. "$(dirname "${BASH_SOURCE[0]}")/rex-fake-fixture.sh"

TMP_ROOT=$(fm_test_tmproot fm-spawn-rex-notifications)
STAGED_DIRS=()
BACKGROUND_PIDS=()

cleanup_rex_notifications() {
  local dir pid
  for pid in ${BACKGROUND_PIDS[@]+"${BACKGROUND_PIDS[@]}"}; do
    kill "$pid" 2>/dev/null || true
  done
  for dir in ${STAGED_DIRS[@]+"${STAGED_DIRS[@]}"}; do
    rm -rf "$dir"
  done
}
trap cleanup_rex_notifications EXIT

# make_case <name> <harness> <id>: an isolated home, project and worktree, plus a
# fake rex whose first tab already reports the worktree as its foreground
# directory, which is what spawn waits for after `treehouse get`.
make_case() {
  local name=$1 harness=$2 id=$3 case_dir
  case_dir="$TMP_ROOT/$name"
  HOME_DIR="$case_dir/home"
  PROJ_DIR="$case_dir/project"
  WT_DIR="$case_dir/wt"
  CASE_DIR=$case_dir
  FAKEBIN_DIR=$(make_spawn_fakebin "$case_dir/fake")
  fm_test_spawn_home "$HOME_DIR" "$harness"
  fm_git_worktree "$PROJ_DIR" "$WT_DIR" "wt-$name"
  fm_test_spawn_brief "$HOME_DIR" "$id"
  make_rex_fake "$case_dir/rex"
  seed_foreground_cwd "$case_dir/rex" 00000003-0000-7000-8000-000000000003 "$WT_DIR"
}

seed_foreground_cwd() {  # <rex-dir> <block-uuid> <cwd>
  printf '{"foreground":{"pid":123,"name":"zsh","path":"/bin/zsh","argv0":"-zsh","cwd":"%s"},"ancestors":[],"last_exit":null}\n' "$3" \
    >"$1/fake/process/$2.json"
}

run_rex_spawn() {  # <id> <spawn args...>
  local id=$1
  shift
  (
    unset TERM_PROGRAM REX_SESSION REX_BLOCK REX_SERVER TMUX
    export FM_REX_FAKE_DIR="$CASE_DIR/rex/fake" REX_BIN_DIR="$CASE_DIR/rex/bin" \
      FM_BACKEND=rex FM_BACKEND_REX_BUNDLE_BIN="$CASE_DIR/rex/no-bundle/rex"
    fm_test_run_spawn "$HOME_DIR" "$WT_DIR" "$FAKEBIN_DIR" "$@"
  )
}

# staged_launch: the command text spawn staged for the pane to source, read from
# the line the fake rex logged as sent into the block.
staged_launch() {
  local line staged
  line=$(grep -F ". '" "$CASE_DIR/rex/fake/sent" | tail -1)
  staged=${line#". '"}
  staged=${staged%"'"}
  [ -f "$staged" ] || fail "no staged launch file found in the sent text: $line"
  STAGED_DIRS+=("$(dirname "$staged")")
  cat "$staged"
}

assert_launch_lacks() {  # <launch> <needle> <msg>
  case "$1" in
    *"$2"*) fail "$3"$'\n'"launch: $1" ;;
  esac
}

# claude_settings_arg <launch>: the single-quoted inline --settings JSON.
claude_settings_arg() {
  printf '%s' "$1" | sed -n "s/.*--settings '\\([^']*\\)'.*/\\1/p"
}

assert_claude_channel() {  # <launch> <channel> <msg>
  local settings
  settings=$(claude_settings_arg "$1")
  [ -n "$settings" ] || fail "$3: no inline --settings in"$'\n'"$1"
  printf '%s' "$settings" | jq -e --arg c "$2" '.preferredNotifChannel == $c and .feedbackDrafts == "off"' >/dev/null \
    || fail "$3: settings $settings"
}

test_claude_ship_and_scout_launch_muted() {
  local id out status launch kind
  for kind in ship scout; do
    id="rexnotif-claude-$kind-q1"
    make_case "claude-$kind" claude "$id"
    if [ "$kind" = ship ]; then
      out=$(run_rex_spawn "$id" "$id" "$PROJ_DIR" --mode no-mistakes --yolo off)
    else
      out=$(run_rex_spawn "$id" "$id" "$PROJ_DIR" --scout)
    fi
    status=$?
    expect_code 0 "$status" "rex claude $kind spawn should succeed"$'\n'"$out"
    launch=$(staged_launch)
    assert_claude_channel "$launch" notifications_disabled "a rex claude $kind must launch with its notification channel disabled"
    assert_contains "$launch" "CLAUDE_CODE_SEND_FEEDBACK=0" "the $kind launch lost its feedback control"
    assert_contains "$launch" '"attribution":{"commit":"","pr":"","sessionUrl":false}' "the $kind launch lost its attribution policy"
    assert_contains "$launch" "--dangerously-skip-permissions" "the $kind launch lost its permission flag"
  done
  pass "rex claude ships and scouts launch with preferredNotifChannel=notifications_disabled and keep their other settings"
}

test_claude_pilot_launches_with_explicit_osc777() {
  local id out status launch watcher
  id="rexnotif-claude-pilot-q2"
  make_case claude-pilot claude "$id"
  printf '\nPilot approach: grill-me\n' >> "$HOME_DIR/data/$id/brief.md"
  # The fake terminal has no agent, so stand in for its Stop hook once spawn arms it.
  (
    for _ in $(seq 1 300); do
      if [ -f "$HOME_DIR/state/$id.busy-gen" ]; then
        "$ROOT/bin/fm-busy-event.sh" apply "$HOME_DIR/state" "$id" idle --current-gen \
          --source claude-hook --event stop --turn-ended >/dev/null 2>&1 && exit 0
      fi
      sleep 0.1
    done
  ) &
  watcher=$!
  BACKGROUND_PIDS+=("$watcher")
  out=$(run_rex_spawn "$id" "$id" "$PROJ_DIR" --pilot --harness claude --model claude-opus-5-5 --effort high)
  status=$?
  # The fake terminal cannot confirm the approach skill invocation, so spawn
  # stops there with the launch already staged.
  expect_code 1 "$status" "a rex pilot spawn should stop only at the unconfirmable approach invocation"$'\n'"$out"
  assert_contains "$out" "approach invocation was not confirmed" "the pilot spawn failed before reaching its approach invocation"
  launch=$(staged_launch)
  assert_claude_channel "$launch" ghostty "a rex claude pilot must launch with the explicit OSC 777 channel"
  pass "a rex claude pilot launches with preferredNotifChannel=ghostty"
}

test_codex_ship_and_scout_launch_muted() {
  local id out status launch kind
  for kind in ship scout; do
    id="rexnotif-codex-$kind-q3"
    make_case "codex-$kind" codex "$id"
    if [ "$kind" = ship ]; then
      out=$(run_rex_spawn "$id" "$id" "$PROJ_DIR" --mode no-mistakes --yolo off)
    else
      out=$(run_rex_spawn "$id" "$id" "$PROJ_DIR" --scout)
    fi
    status=$?
    expect_code 0 "$status" "rex codex $kind spawn should succeed"$'\n'"$out"
    launch=$(staged_launch)
    assert_contains "$launch" " -c tui.notifications=false" "a rex codex $kind must launch with its TUI notifications off"
    assert_launch_lacks "$launch" "tui.notifications=true" "a rex codex $kind enabled TUI notifications"
    assert_launch_lacks "$launch" "tui.notification_method" "a rex codex $kind chose a notification transport"
    assert_contains "$launch" "--disable hooks" "the $kind launch lost its hook posture"
    assert_contains "$launch" "-c 'notify=[" "the $kind launch lost its turn-end notify program"
    assert_contains "$launch" "$id.turn-ended" "the $kind notify program no longer names its turn-end marker"
  done
  pass "rex codex ships and scouts launch with -c tui.notifications=false and keep their hook and notify wiring"
}

# A tutor is the other worker the captain talks to, so its harness notification
# is enabled like a pilot's; it needs no approach invocation, so the spawn completes.
test_codex_tutor_launches_with_explicit_osc9() {
  local id out status launch
  id="rexnotif-codex-tutor-q5"
  make_case codex-tutor codex "$id"
  printf '\nThis is a TUTOR task: an interactive Socratic tutoring session with the captain, not a delivery.\n' \
    >> "$HOME_DIR/data/$id/brief.md"
  out=$(run_rex_spawn "$id" "$id" "$PROJ_DIR" --tutor)
  status=$?
  expect_code 0 "$status" "rex codex tutor spawn should succeed"$'\n'"$out"
  launch=$(staged_launch)
  assert_contains "$launch" " -c tui.notifications=true -c 'tui.notification_method=\"osc9\"'" \
    "a rex codex tutor must enable its TUI notifications over OSC 9"
  assert_launch_lacks "$launch" "tui.notifications=false" "a rex codex tutor was muted"
  pass "a rex codex tutor launches with tui.notifications=true over OSC 9"
}

make_seeded_secondmate_home() {  # <home> <id>
  local home=$1 id=$2
  mkdir -p "$home/bin" "$home/data"
  printf '# Firstmate\n' > "$home/AGENTS.md"
  printf '%s\n' "$id" > "$home/.fm-secondmate-home"
  printf 'charter for %s\n' "$id" > "$home/data/charter.md"
  printf '%s\n' 'projects/' 'state/' 'data/' 'config/' '.no-mistakes/' > "$home/.gitignore"
  git -C "$home" init -q -b main
}

test_codex_secondmate_launches_muted_with_hooks_kept() {
  local id sm out status launch
  id="rexnotif-codex-sm-q4"
  make_case codex-secondmate codex "$id"
  sm="$CASE_DIR/secondmate-home"
  make_seeded_secondmate_home "$sm" "$id"
  out=$(run_rex_spawn "$id" "$id" "$sm" --secondmate)
  status=$?
  expect_code 0 "$status" "rex codex secondmate spawn should succeed"$'\n'"$out"
  launch=$(staged_launch)
  assert_contains "$launch" " -c tui.notifications=false" "a rex codex secondmate must launch with its TUI notifications off"
  assert_launch_lacks "$launch" "--disable hooks" "the secondmate launch lost its hook layer"
  pass "a rex codex secondmate launches with -c tui.notifications=false and keeps its hooks"
}

test_claude_secondmate_keeps_its_generated_settings() {
  local id sm out status launch
  id="rexnotif-claude-sm-q5"
  make_case claude-secondmate claude "$id"
  sm="$CASE_DIR/secondmate-home"
  make_seeded_secondmate_home "$sm" "$id"
  out=$(run_rex_spawn "$id" "$id" "$sm" --secondmate)
  status=$?
  expect_code 0 "$status" "rex claude secondmate spawn should succeed"$'\n'"$out"
  launch=$(staged_launch)
  assert_contains "$launch" "--settings '$(cd "$HOME_DIR/state" && pwd -P)/$id.claude-settings.json'" \
    "the claude secondmate must still launch from its generated settings file"
  assert_launch_lacks "$launch" "preferredNotifChannel" "a claude secondmate carried an inline notification channel"
  assert_launch_lacks "$launch" "tui.notifications" "a claude launch carried a codex flag"
  pass "a rex claude secondmate keeps its generated settings file, leaving its notification channel to its home settings"
}

test_tmux_launch_carries_no_notification_setting() {
  local id out status launch harness
  for harness in claude codex; do
    id="rexnotif-tmux-$harness-q6"
    make_case "tmux-$harness" "$harness" "$id"
    : > "$CASE_DIR/launch.log"
    out=$(FM_FAKE_LAUNCH_LOG="$CASE_DIR/launch.log" FM_BACKEND=tmux \
      fm_test_run_spawn "$HOME_DIR" "$WT_DIR" "$FAKEBIN_DIR" "$id" "$PROJ_DIR" --mode no-mistakes --yolo off)
    status=$?
    expect_code 0 "$status" "tmux $harness spawn should succeed"$'\n'"$out"
    launch=$(cat "$CASE_DIR/launch.log")
    assert_launch_lacks "$launch" "preferredNotifChannel" "a tmux $harness launch carried a notification channel"
    assert_launch_lacks "$launch" "tui.notifications" "a tmux $harness launch carried a notification flag"
  done
  pass "a tmux launch carries no notification setting on either harness"
}

test_claude_ship_and_scout_launch_muted
test_claude_pilot_launches_with_explicit_osc777
test_codex_ship_and_scout_launch_muted
test_codex_tutor_launches_with_explicit_osc9
test_codex_secondmate_launches_muted_with_hooks_kept
test_claude_secondmate_keeps_its_generated_settings
test_tmux_launch_carries_no_notification_setting

echo "# all fm-spawn-rex-notifications tests passed"
