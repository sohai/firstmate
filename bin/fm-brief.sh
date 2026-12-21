#!/usr/bin/env bash
# Scaffold a crewmate brief or persistent secondmate charter at
# data/<task-id>/brief.md under the active firstmate home.
# For ordinary tasks, the standard Setup/Rules/Definition-of-done contract is
# filled in. Ship and scout `# Task` sections have two subsections Firstmate
# fills before dispatch: `{TASK}` under `## Captain's intent` (the captain's
# own ask plus the context needed to read it, including the substance of any
# report, decision, or PR the ask refers to, without added speaker labels or
# direct address) and `{FIRSTMATE_SPEC}`
# under `## Firstmate spec` (build instructions, which are never the captain's
# intent). bin/fm-dod-lib.sh owns the no-mistakes `--intent` contract those
# subsections feed; bin/fm-spawn.sh refuses leftover placeholders and a
# `## Captain's intent` line opening with a Captain label or address. Secondmate
# charters still use a single `{TASK}` charter fill. Firstmate may adjust other
# sections when the task genuinely deviates (e.g. working an existing external
# PR instead of shipping a new one).
# Usage: fm-brief.sh <task-id> <repo-name> --mode <no-mistakes|direct-PR|local-only> [--branch-prefix <prefix>] [--base-branch <branch>] [--forge <none|gerrit|forgejo|external> [--shape squash]] [--pr <auto|manual>] [--closes <issue>] [--herdr-lab]
#        fm-brief.sh <task-id> [<repo-name>] --scout [--base-branch <branch>] [--herdr-lab]
#        fm-brief.sh <task-id> <repo-name> --pilot --approach <grill-with-docs|grill-me|wayfinder> [--harness <claude|agy>] [--base-branch <branch>] [--herdr-lab]
#        fm-brief.sh <task-id> <repo-name> --tutor [--base-branch <branch>] [--herdr-lab]
#        fm-brief.sh <task-id> --secondmate {<project>...|--no-projects}
#   --scout writes the scout contract instead: the deliverable is a report at
#   data/<task-id>/report.md (no branch, no push, no PR) and the worktree is scratch.
#   It offers the Lavish review loop only when `fm-bootstrap.sh lavish-compatible`
#   confirms the legacy board-compatibility floor; otherwise it asks for a text report.
#   --pilot writes the pilot contract: an interactive shaping session the captain
#   holds directly with the worker in its own terminal (AGENTS.md section 1;
#   the pilot-sessions skill owns when to launch one and how firstmate files
#   its output). It requires
#   --approach, which names the interview the pilot runs and is
#   refused elsewhere. --harness names the harness the pilot will be spawned on
#   (default claude, which runs the approach as a Matt Pocock skill; agy runs
#   Antigravity's built-in /grill-me and takes only that approach); the brief
#   records a non-claude choice and bin/fm-spawn.sh refuses a launch that does
#   not match it. bin/fm-pilot-lib.sh owns the supported pairs.
#   A pilot never edits the project, pushes, opens a PR, or
#   dispatches work; its worktree is scratch for reading and throwaway
#   prototypes, and everything durable goes under data/<task-id>/ (spec.md,
#   map.md for wayfinder, decisions.md, glossary.md, tickets/<n>-<slug>.md).
#   On every launch it first resumes from whatever already sits there, and it
#   reports only done (with the artifact paths) or a genuine blocker, because a
#   pilot waiting on the captain is healthy. The pilot's role identity comes from
#   bin/fm-dod-lib.sh at spawn like every worker's. The home include (below)
#   still applies to a pilot, but the pilot brief's "Talking to the captain"
#   section explicitly supersedes any rule there that a worker never addresses
#   the captain, so the include's engineering guidance survives while its
#   translation rule does not; the include's own header already defers to every
#   other section.
#   --tutor writes the tutor contract: an interactive Socratic tutoring session
#   the captain holds directly with the worker in its own terminal, sharing the
#   pilot's talking-to-the-captain and project-safety rules (the tutor-sessions
#   skill owns when to launch one and how firstmate reads its output). It teaches
#   with the vendored socratic-tutor method under that skill's references/, which
#   it reads by path, so it needs no typed skill invocation on a supported
#   harness. Its durable outputs live under data/<task-id>/ (progress.md, the
#   skill map and the evidence behind each level, which replaces the method's
#   pasted save-state block; notes.md; open-questions.md), and every launch
#   resumes from progress.md when one exists.
#   --secondmate writes a persistent secondmate charter. The project list
#   is cloned into the secondmate home, while the natural-language scope
#   tells the main firstmate when to route work there; routine churn stays in its own home;
#   captain-relevant escalations and marked from-firstmate replies append to this
#   home's status file.
#   --no-projects writes a project-less charter for a domain whose subject is the
#   firstmate repo itself (its home is a firstmate worktree, its crews take pooled
#   worktrees of the same repo). It is mutually exclusive with a project list, and
#   omitting both still fails loudly so an accidental omission is never silent.
#   Set FM_SECONDMATE_CHARTER='<charter>' to fill the charter text.
#   Set FM_SECONDMATE_SCOPE='<scope>' to write a routing scope distinct from the charter text.
#   --herdr-lab is mandatory when the task will issue Herdr lifecycle commands.
#   It adds the hard isolation contract backed by bin/fm-herdr-lab.sh.
#   The flag must be explicit because {TASK} and {FIRSTMATE_SPEC} are filled
#   after scaffolding and the caller-supplied repo string cannot reliably
#   identify this repo. Briefs made without it carry a loud declaration so an
#   omitted contract cannot be silent.
# For ship tasks, --mode is REQUIRED and shapes the definition of done. Firstmate
# resolves it per task at intake (AGENTS.md section 7); data/projects.md holds the
# captain's standing posture as context, and this script never reads it:
#   no-mistakes  implement -> /no-mistakes pipeline -> PR -> configured merge authority
#   direct-PR    implement -> push + open PR via gh-axi (no pipeline) -> configured merge authority
#   local-only   implement on branch, stop and report "ready in branch" (no push/PR);
#                the configured merge authority approves, firstmate fast-forwards the
#                local base branch (default branch unless --base-branch names one)
# no-mistakes-prod-only is a registry policy, not a task mode; resolve it to one of
# the three concrete modes at intake before calling this script.
# --branch-prefix <prefix> optionally overrides the ship branch's "fm/" prefix, so
# the resolved branch is "<prefix><task-id>" instead of the default "fm/<task-id>".
# Pass an empty prefix ("--branch-prefix ''") for a bare "<task-id>" branch, or a
# conventional prefix such as "fix/" - useful for a third-party project that does
# not use this tooling and should not see an "fm/"-branded branch or PR. Defaults
# to "fm/" when omitted, so every existing installation's branch names are
# unchanged. Like --mode, this script never reads data/projects.md for it: the
# registry's optional "branch=<prefix>" annotation (bin/fm-project-mode.sh's
# header owns that format and its --branch-prefix query) is the captain's
# standing per-project preference, and firstmate resolves it per task at intake
# and passes the explicit flag. Refused on --scout and --secondmate: a scout
# makes no branch and a charter is not a delivery contract.
# --base-branch <branch> starts the task from origin's <branch> instead of the
# repository default, for work that belongs on a named integration, feature, or
# release branch. It writes a "Base branch: <branch>" line under `# Setup`, which
# bin/fm-spawn.sh requires to agree with the same --base-branch it is passed to
# choose the copy's starting point, and a ship's Definition of done then lands on
# that branch: no-mistakes and direct-PR target it with their pull request, and
# local-only has bin/fm-merge-local.sh fast-forward it in the project's local
# copy instead of the branch the clone's origin/HEAD record names, so the captain
# names the branch once at intake and never re-points that record by hand.
# bin/fm-dod-lib.sh's fm_base_branch_valid owns which deliveries accept one
# (every mode; refused only on a forge). Refused on --secondmate.
# --forge names the project's forge, defaults to none, and is orthogonal to --mode
# exactly as the registry's `forge=` token is. It is the captain's confirmed
# registry binding, read from data/projects.md at intake and passed here; this
# script never infers a forge and never looks the binding up, and bin/fm-spawn.sh
# refuses a brief whose forge disagrees with the registry. bin/fm-project-mode.sh's
# header owns what the binding means, and bin/fm-dod-lib.sh owns what `gerrit`,
# `forgejo`, and `external` change in the Definition of done. On `forgejo` this
# script also names tea instead of gh-axi in the ship brief's forge-CLI rule, and
# on `external` that rule names no forge CLI, because the home's review tool is
# the only publishing tool. A forge on --mode local-only is refused, because that
# mode publishes nothing, and `external` also refuses no-mistakes.
# --pr names who writes the pull request's title and body, defaults to auto, and
# is the explicit task-side form of the registry's `pr=manual` token exactly as
# --forge is of `forge=`: read from data/projects.md at intake and passed here,
# never looked up or inferred, and bin/fm-spawn.sh refuses a brief that
# disagrees with the registry. `manual` renders a no-mistakes brief whose worker
# writes the PR text itself with the pipeline's pr and ci steps skipped, and
# records " pr=manual" on the Delivery contract line. bin/fm-dod-lib.sh's
# fm_pr_text_valid owns where it is accepted: no-mistakes with no forge only.
# --shape names how a forge=gerrit task is published, and only `squash` - one
# change - is accepted: `stack` is refused until a stack can be watched by its
# membership pinned when its watch is armed, because the merge watch follows one
# change.
# It defaults to squash on gerrit and is refused without it.
# --upstream-consent <host>/<owner>/<repo> records the captain's one-off
# approval for this one task to publish to that repository when it is
# firstmate's own upstream. It renders as an `upstream-consent=` token on the
# Delivery contract line, bin/fm-spawn.sh checks it against this home's role
# authority and records it in the task record, and bin/fm-promote.sh honors it
# the same way. Ship-only: a scout publishes nothing and a charter is not a
# delivery contract.
# --closes <issue> names the one issue this task fixes, as a positive number the
# caller states explicitly: it is never inferred from the task id, title, or
# branch. It renders a `closes=<n>` token on the Delivery contract line and tells
# the worker to pass `--closes <n>` on every `no-mistakes axi run` that starts a
# run (under pr=manual, which skips the pr step, it names only a plain
# `Closes #<n>` line in the PR body the worker owns). bin/fm-spawn.sh checks it against its own --closes and records
# it in the task record, and bin/fm-promote.sh takes it the same way. Without the
# flag the brief is unchanged. Ship-only; bin/fm-dod-lib.sh's fm_closes_valid
# owns where it is accepted: no-mistakes with no forge only.
# --project <dir> is the task's project directory, used to detect when a ship
# brief would publish to firstmate's own repository: for such a task this
# scaffold refuses a publishing mode that the home's role or recorded consent
# does not authorize, before the contract exists. Pass it on every ship
# scaffold so detection does not depend on the caller recognizing the repo;
# bin/fm-spawn.sh repeats the check at launch regardless.
# The generated ship brief records the chosen mode as a fixed machine-readable
# "Delivery contract: mode=<mode>" line, followed by " forge=gerrit shape=squash"
# on Gerrit, " forge=forgejo" on Forgejo, or " forge=external" on an external
# review tool, then " pr=manual" when the worker owns the PR text. bin/fm-spawn.sh reads that line and
# refuses to launch a ship task whose explicit --mode or registered forge
# disagrees, so an adjusted brief and the recorded task metadata cannot drift
# apart.
# Ship briefs begin with a worktree-isolation assertion before the branch step.
# Every crewmate scaffold carries one shared rule against administering the
# infrastructure every lane shares - the no-mistakes daemon and the worktree pool
# their own slot came from - so ship, scout, pilot, and tutor cannot drift apart. A secondmate
# charter omits it: that home allocates and returns slots for its own crewmates.
# --mode, --forge, --shape, and --pr are refused on scout, pilot, tutor, and secondmate
# scaffolds: a scout's deliverable is a report and a pilot's or tutor's is its session
# artifacts rather than a merge, and a charter is not a delivery contract.
# There is no --yolo flag here. The worker never owns merge decisions, so yolo is
# a spawn-time and firstmate-side input only (AGENTS.md section 7).
# Every scaffold's status protocol distinguishes the configured
# declared-external-wait verb (FM_CLASSIFY_PAUSED_VERB, default "paused") from
# "blocked:": pause for a known wait expected to clear on its own, including
# the worker's own background work, pipeline or long command; blocked when
# firstmate must act. The first-sight alert remains; repeats use the long cadence.
# Emission-time syntax and legacy unknown-time handling are owned by
# bin/fm-classify-lib.sh; each scaffold renders the stamp as a literal <epoch>
# placeholder the worker replaces with a numeric Unix time as it appends, so a
# scaffold never emits a substitution a file-write tool would copy through.
# Every scaffold also carries the steering-inbox receive-and-ack section:
# process state/<id>.inbox/*.msg in order and acknowledge each by moving it to
# handled/ (record, doorbell, and ladder owned by bin/fm-task-inbox-lib.sh).
# Ship tasks include a project-memory section bounding crewmate edits to a
# project's AGENTS.md/CLAUDE.md: only corrections of factually wrong
# information, including wrong information the task itself introduced - never
# additions of missing knowledge. A correction edits only the wrong text and
# never runs fm-ensure-agents-md.sh, whose inserted sections and created
# pointer file are themselves additions.
# Scaffolds carry no role scope: fm-spawn.sh supplies fm_brief_worker_role from
# fm-dod-lib.sh to every task worker's launch brief, so this file never becomes a
# second owner of a contract that must stay current across relaunches.
# A home may carry standing worker instructions without editing this tracked
# script: when config/brief-include.md exists under the active home, ship,
# scout, pilot, and tutor scaffolds append its text verbatim as their last section, "# Home brief
# additions", which defers to every other section of the brief. It goes last
# because the machine-read `# Task` heading resolves to its first match, so
# appended text can never shadow it; a later scout promotion appends its ship
# contract below it, which that position-free deference already covers. An
# absent or blank file changes nothing; a present path that is not a readable
# regular file, or text carrying its own "Delivery contract: mode=" line (which
# a later scout promotion could not outrank), stops the scaffold before
# anything is written. Secondmate charters never take it.
# Refuses to overwrite an existing brief.
set -eu

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  awk '
    NR == 1 { next }
    /^#/ { sub(/^# ?/, ""); print; next }
    { exit }
  ' "$0"
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
esac

# shellcheck source=bin/fm-marker-lib.sh
. "$SCRIPT_DIR/fm-marker-lib.sh"
# shellcheck source=bin/fm-classify-lib.sh
. "$SCRIPT_DIR/fm-classify-lib.sh"
# shellcheck source=bin/fm-dod-lib.sh
. "$SCRIPT_DIR/fm-dod-lib.sh"
# shellcheck source=bin/fm-pilot-lib.sh
. "$SCRIPT_DIR/fm-pilot-lib.sh"
# shellcheck source=bin/fm-role-lib.sh
. "$SCRIPT_DIR/fm-role-lib.sh"
# shellcheck source=bin/fm-watch-doorbell.sh
. "$SCRIPT_DIR/fm-watch-doorbell.sh"
PAUSED_VERB=${FM_CLASSIFY_PAUSED_VERB:-$FM_CLASSIFY_PAUSED_VERB_DEFAULT}
IFS= read -r -d '' CREWMATE_PAUSE_INSTRUCTIONS <<EOF || true
   Use \`$PAUSED_VERB: {why}\` - distinct from \`blocked:\` - when deliberately waiting for work or an external condition expected to clear on its own.
   Before ending your turn with your own background shell or monitor still running, or before waiting on your own pipeline run, a long foreground command, or your own validation round, append \`$PAUSED_VERB [wait=job] [at=<epoch>]: {job and completion condition}\` to the status file.
   Name what you are waiting for and what will let you resume; do not repeat the declaration on every poll.
   Do not declare active implementation or reasoning as a wait.
   Firstmate may still raise one first-sight alert; the declared wait then uses the existing long recheck cadence instead of repeated possible-wedge alarms.
   When you know when the wait clears, include \`until <YYYY-MM-DDTHH:MMZ>\` (UTC) for a recheck at that time; for your own background job or command with a timeout, that time is its start plus its timeout, rounded up to the minute.
   Follow the resolution rule below when the wait clears, then resume the task.
   Use \`blocked:\` when you are stuck and need help.
EOF

resolve_directory_input() {
  local name=$1 path=$2 resolved
  case "$path" in
    /*) printf '%s\n' "$path"; return 0 ;;
  esac
  resolved=$(CDPATH='' cd -- "$path" 2>/dev/null && pwd -P) || {
    echo "error: $name directory cannot be resolved: $path" >&2
    return 1
  }
  printf '%s\n' "$resolved"
}

FM_ROOT="${FM_ROOT_OVERRIDE:-$(cd "$SCRIPT_DIR/.." && pwd)}"
FM_HOME=$(resolve_directory_input FM_HOME "${FM_HOME:-${FM_ROOT_OVERRIDE:-$FM_ROOT}}") || exit 1
if [ -n "${FM_DATA_OVERRIDE:-}" ]; then
  DATA=$(resolve_directory_input FM_DATA_OVERRIDE "$FM_DATA_OVERRIDE") || exit 1
else
  DATA="$FM_HOME/data"
fi
if [ -n "${FM_STATE_OVERRIDE:-}" ]; then
  STATE=$(resolve_directory_input FM_STATE_OVERRIDE "$FM_STATE_OVERRIDE") || exit 1
else
  STATE="$FM_HOME/state"
fi
CONFIG="${FM_CONFIG_OVERRIDE:-$FM_HOME/config}"
case "$CONFIG" in /*) ;; *) CONFIG="$PWD/$CONFIG" ;; esac
KIND=ship
HERDR_LAB=0
NO_PROJECTS=0
APPROACH=
APPROACH_SET=0
PILOT_HARNESS=claude
PILOT_HARNESS_SET=0
MODE=
MODE_SET=0
BRANCH_PREFIX=fm/
BRANCH_PREFIX_SET=0
BASE_BRANCH=
BASE_BRANCH_SET=0
FORGE=none
FORGE_SET=0
SHAPE=
SHAPE_SET=0
PR_TEXT=auto
PR_TEXT_SET=0
UPSTREAM_CONSENT=
UPSTREAM_CONSENT_SET=0
CLOSES=
CLOSES_SET=0
PROJECT_DIR=
PROJECT_DIR_SET=0
POS=()
want_value=
for a in "$@"; do
  if [ -n "$want_value" ]; then
    case "$a" in
      --*) echo "error: --$want_value requires a value" >&2; exit 1 ;;
    esac
    case "$want_value" in
      mode) MODE=$a; MODE_SET=1 ;;
      branch-prefix) BRANCH_PREFIX=$a; BRANCH_PREFIX_SET=1 ;;
      base-branch) BASE_BRANCH=$a; BASE_BRANCH_SET=1 ;;
      forge) FORGE=$a; FORGE_SET=1 ;;
      shape) SHAPE=$a; SHAPE_SET=1 ;;
      pr) PR_TEXT=$a; PR_TEXT_SET=1 ;;
      upstream-consent) UPSTREAM_CONSENT=$a; UPSTREAM_CONSENT_SET=1 ;;
      closes) CLOSES=$a; CLOSES_SET=1 ;;
      project) PROJECT_DIR=$a; PROJECT_DIR_SET=1 ;;
      approach) APPROACH=$a; APPROACH_SET=1 ;;
      harness) PILOT_HARNESS=$a; PILOT_HARNESS_SET=1 ;;
      *) echo "error: internal parser state for --$want_value" >&2; exit 1 ;;
    esac
    want_value=
    continue
  fi
  case "$a" in
    --scout) KIND=scout ;;
    --pilot) KIND=pilot ;;
    --tutor) KIND=tutor ;;
    --approach) want_value=approach ;;
    --approach=*) APPROACH=${a#--approach=}; APPROACH_SET=1 ;;
    --harness) want_value=harness ;;
    --harness=*) PILOT_HARNESS=${a#--harness=}; PILOT_HARNESS_SET=1 ;;
    --secondmate) KIND=secondmate ;;
    --herdr-lab) HERDR_LAB=1 ;;
    --no-projects) NO_PROJECTS=1 ;;
    --mode) want_value=mode ;;
    --mode=*) MODE=${a#--mode=}; MODE_SET=1 ;;
    --branch-prefix) want_value="branch-prefix" ;;
    --branch-prefix=*) BRANCH_PREFIX=${a#--branch-prefix=}; BRANCH_PREFIX_SET=1 ;;
    --base-branch) want_value="base-branch" ;;
    --base-branch=*) BASE_BRANCH=${a#--base-branch=}; BASE_BRANCH_SET=1 ;;
    --forge) want_value=forge ;;
    --forge=*) FORGE=${a#--forge=}; FORGE_SET=1 ;;
    --pr) want_value="pr" ;;
    --pr=*) PR_TEXT=${a#--pr=}; PR_TEXT_SET=1 ;;
    --shape) want_value=shape ;;
    --shape=*) SHAPE=${a#--shape=}; SHAPE_SET=1 ;;
    --upstream-consent) want_value="upstream-consent" ;;
    --upstream-consent=*) UPSTREAM_CONSENT=${a#--upstream-consent=}; UPSTREAM_CONSENT_SET=1 ;;
    --closes) want_value="closes" ;;
    --closes=*) CLOSES=${a#--closes=}; CLOSES_SET=1 ;;
    --project) want_value="project" ;;
    --project=*) PROJECT_DIR=${a#--project=}; PROJECT_DIR_SET=1 ;;
    # yolo never reaches the worker: it is firstmate's merge authority, not a
    # brief input. Refuse it loudly so it is never silently dropped here and then
    # believed to have been recorded.
    --yolo|--yolo=*) echo "error: --yolo is not a brief input; pass it to bin/fm-spawn.sh, which records the task's merge posture" >&2; exit 1 ;;
    *) POS+=("$a") ;;
  esac
done
[ -z "$want_value" ] || { echo "error: --$want_value requires a value" >&2; exit 1; }

# Ship delivery mode is an explicit per-task decision (AGENTS.md section 7). A
# missing or invalid value stops the scaffold rather than silently defaulting.
if [ "$KIND" = ship ]; then
  [ "$MODE_SET" -eq 1 ] || {
    echo "error: ship briefs require --mode <no-mistakes|direct-PR|local-only>; resolve it at intake from the captain's instruction and the project's registered posture in data/projects.md" >&2
    exit 1
  }
  case "$MODE" in
    no-mistakes|direct-PR|local-only) ;;
    no-mistakes-prod-only)
      echo "error: no-mistakes-prod-only is a registry policy, not a task mode; classify this task's surface and resolve it to no-mistakes or direct-PR at intake" >&2
      exit 1 ;;
    *) echo "error: --mode must be one of no-mistakes, direct-PR, local-only (got '$MODE')" >&2; exit 1 ;;
  esac
elif [ "$MODE_SET" -eq 1 ]; then
  echo "error: --mode applies only to ship briefs; a scout delivers a report, a pilot or tutor delivers session artifacts, and a secondmate charter is not a delivery contract" >&2
  exit 1
fi

# A pilot's approach is the one decision its brief cannot default: it names the
# skill the captain is about to be interviewed with.
if [ "$KIND" = pilot ]; then
  [ "$APPROACH_SET" -eq 1 ] || {
    echo "error: pilot briefs require --approach <grill-with-docs|grill-me|wayfinder>; choose it at intake (the pilot-sessions skill owns the choice)" >&2
    exit 1
  }
  case "$APPROACH" in
    grill-with-docs|grill-me|wayfinder) ;;
    *) echo "error: --approach must be one of grill-with-docs, grill-me, wayfinder (got '$APPROACH')" >&2; exit 1 ;;
  esac
  fm_pilot_validate_approach "$APPROACH" "$PILOT_HARNESS" || exit 1
elif [ "$APPROACH_SET" -eq 1 ]; then
  echo "error: --approach applies only to pilot briefs" >&2
  exit 1
fi
if [ "$KIND" != pilot ] && [ "$PILOT_HARNESS_SET" -eq 1 ]; then
  echo "error: --harness applies only to pilot briefs; every other kind chooses its harness at spawn" >&2
  exit 1
fi

# A ship branch's prefix is optional per-project cosmetics, not a delivery
# decision, but it still only makes sense where a branch is actually created.
if [ "$KIND" != ship ] && [ "$BRANCH_PREFIX_SET" -eq 1 ]; then
  echo "error: --branch-prefix applies only to ship briefs; a scout, pilot, or tutor makes no branch and a secondmate charter is not a delivery contract" >&2
  exit 1
fi
case "$BRANCH_PREFIX" in
  *' '*) echo "error: --branch-prefix must not contain a space (got '$BRANCH_PREFIX')" >&2; exit 1 ;;
  -*) echo "error: --branch-prefix must not start with '-' (got '$BRANCH_PREFIX')" >&2; exit 1 ;;
esac
# The forge is validated against the same closed set the renderers enforce, so a
# typo or an impossible mode/forge pair stops here rather than reaching a worker.
if [ "$KIND" = ship ]; then
  fm_forge_valid_for_mode "$FORGE" "$MODE" "fm-brief.sh --forge" || exit 1
  fm_pr_text_valid "$PR_TEXT" "$MODE" "$FORGE" "fm-brief.sh --pr" || exit 1
  if [ "$FORGE" = gerrit ]; then
    [ "$SHAPE_SET" -eq 1 ] || SHAPE=squash
    case "$SHAPE" in
      squash) ;;
      stack)
        echo "error: --shape stack is refused: a stack is several changes, and it must be watched by its membership pinned when its watch is armed, which this fleet does not yet do - the merge watch follows exactly one change, so a stack's wake could report one change as the whole stack; publish --shape squash" >&2
        exit 1 ;;
      *) echo "error: --shape must be squash (got '$SHAPE')" >&2; exit 1 ;;
    esac
  elif [ "$SHAPE_SET" -eq 1 ]; then
    echo "error: --shape applies only with --forge gerrit, where the worker publishes the change itself" >&2
    exit 1
  fi
  # A Forgejo project's pull requests are handled with tea, so the ship brief's
  # forge-CLI rule names it instead of gh-axi; an external review tool has no
  # forge CLI at all; every other forge keeps gh-axi.
  if [ "$FORGE" = forgejo ]; then
    FORGE_RULE_LINE="Use tea for Forgejo operations and chrome-devtools-axi for browser operations."
  elif [ "$FORGE" = external ]; then
    FORGE_RULE_LINE="Publish only through the review tool your Definition of done names, and use chrome-devtools-axi for browser operations."
  else
    FORGE_RULE_LINE="Use gh-axi for GitHub operations and chrome-devtools-axi for browser operations."
  fi
elif [ "$FORGE_SET" -eq 1 ] || [ "$SHAPE_SET" -eq 1 ] || [ "$PR_TEXT_SET" -eq 1 ]; then
  echo "error: --forge, --shape, and --pr apply only to ship briefs; a scout, pilot, or tutor delivers no merge and a secondmate charter is not a delivery contract" >&2
  exit 1
fi
if [ "$BASE_BRANCH_SET" -eq 1 ]; then
  if [ "$KIND" = secondmate ] || [ -z "$BASE_BRANCH" ]; then
    echo "error: --base-branch takes a branch name and applies only to ship, scout, pilot, and tutor briefs" >&2
    exit 1
  fi
  fm_base_branch_valid "$BASE_BRANCH" "$MODE" "$FORGE" "fm-brief.sh --base-branch" || exit 1
fi
if [ "$KIND" != ship ]; then
  [ "$UPSTREAM_CONSENT_SET" -eq 0 ] || {
    echo "error: --upstream-consent applies only to ship briefs; a scout, pilot, or tutor publishes nothing and a charter is not a delivery contract" >&2
    exit 1
  }
  [ "$PROJECT_DIR_SET" -eq 0 ] || {
    echo "error: --project applies only to ship briefs" >&2
    exit 1
  }
  [ "$CLOSES_SET" -eq 0 ] || {
    echo "error: --closes applies only to ship briefs; a scout publishes nothing and a charter is not a delivery contract" >&2
    exit 1
  }
fi
if [ "$CLOSES_SET" -eq 1 ]; then
  [ -n "$CLOSES" ] || {
    echo "error: --closes requires a positive issue number" >&2
    exit 1
  }
  fm_closes_valid "$CLOSES" "$MODE" "$FORGE" "fm-brief.sh --closes" || exit 1
fi
if [ "$UPSTREAM_CONSENT_SET" -eq 1 ]; then
  [ -n "$UPSTREAM_CONSENT" ] || {
    echo "error: --upstream-consent requires a non-empty <host>/<owner>/<repo> value" >&2
    exit 1
  }
  fm_role_scope_valid "$UPSTREAM_CONSENT" || {
    echo "error: --upstream-consent must be <host>/<owner>/<repo> (got '$UPSTREAM_CONSENT')" >&2
    exit 1
  }
  UPSTREAM_CONSENT=$(fm_role_scope_norm "$UPSTREAM_CONSENT")
fi
# Self-repository pre-gate for a publishing ship brief: detectable only when
# --project was passed, so the check runs here only then. bin/fm-spawn.sh
# repeats it at launch with the resolved project path.
if [ "$KIND" = ship ] && [ "$MODE" != local-only ] && [ "$PROJECT_DIR_SET" -eq 1 ]; then
  [ -n "$PROJECT_DIR" ] || {
    echo "error: --project requires a non-empty directory" >&2
    exit 1
  }
  gate_rc=0
  fm_role_gate_self_publish "$FM_HOME" "$CONFIG" "$PROJECT_DIR" "$FM_ROOT" "$UPSTREAM_CONSENT" || gate_rc=$?
  case $gate_rc in
    0 | 2) ;;
    *)
      echo "error: $FM_ROLE_PUB_DENIAL" >&2
      echo "error: to let this home publish to ${FM_ROLE_PUB_TARGET:-that repository}, write 'maintainer ${FM_ROLE_PUB_TARGET:-<host>/<owner>/<repo>}' into $CONFIG/firstmate-role (docs/configuration.md \"Firstmate role\"), or pass --upstream-consent ${FM_ROLE_PUB_TARGET:-<host>/<owner>/<repo>} for this one task with the captain's explicit approval" >&2
      exit 1
      ;;
  esac
fi
[ -n "${POS[0]:-}" ] || {
  echo "error: briefs require a task id as the first positional argument; see fm-brief.sh --help" >&2
  exit 1
}
ID=${POS[0]}
BRANCH="$BRANCH_PREFIX$ID"
if ! git check-ref-format --branch "$BRANCH" >/dev/null 2>&1; then
  echo "error: --branch-prefix and task id must form a valid git branch (got '$BRANCH')" >&2
  exit 1
fi
printf -v BRANCH_Q '%q' "$BRANCH"

if [ "$KIND" = secondmate ] && [ "$HERDR_LAB" -eq 1 ]; then
  echo "error: --herdr-lab applies only to crewmate ship, scout, pilot, or tutor briefs" >&2
  exit 1
fi

if [ "$NO_PROJECTS" -eq 1 ] && [ "$KIND" != secondmate ]; then
  echo "error: --no-projects applies only to --secondmate charters" >&2
  exit 1
fi

# The optional home-local include is read before anything is written, so an
# unusable file never leaves a partial scaffold behind.
BRIEF_INCLUDE_FILE="$CONFIG/brief-include.md"
BRIEF_INCLUDE_BODY=
if [ "$KIND" != secondmate ] && { [ -e "$BRIEF_INCLUDE_FILE" ] || [ -L "$BRIEF_INCLUDE_FILE" ]; }; then
  { [ -f "$BRIEF_INCLUDE_FILE" ] && BRIEF_INCLUDE_BODY=$(cat "$BRIEF_INCLUDE_FILE" 2>/dev/null); } || {
    echo "error: $BRIEF_INCLUDE_FILE must be a readable regular file" >&2
    exit 1
  }
  if printf '%s\n' "$BRIEF_INCLUDE_BODY" | grep -q '^Delivery contract: mode='; then
    echo "error: $BRIEF_INCLUDE_FILE must not carry a 'Delivery contract: mode=' line; the delivery mode is a per-task --mode decision" >&2
    exit 1
  fi
  [ -n "$(printf '%s' "$BRIEF_INCLUDE_BODY" | tr -d '[:space:]')" ] || BRIEF_INCLUDE_BODY=
fi

# Append the include as the last section of a ship or scout scaffold.
append_brief_include() {
  [ -n "$BRIEF_INCLUDE_BODY" ] || return 0
  printf '\n%s\n%s\n%s\n' \
    '# Home brief additions' \
    "These are this home's standing additions; every other section of this brief takes precedence over anything here that conflicts." \
    "$BRIEF_INCLUDE_BODY" >> "$BRIEF"
}

BRIEF="$DATA/$ID/brief.md"
[ -e "$BRIEF" ] && { echo "error: $BRIEF already exists" >&2; exit 1; }
# A scout needs no repository; a ship brief names the one it delivers into.
REPO=${POS[1]:-}
if [ "$KIND" = ship ] && [ -z "$REPO" ]; then
  echo "error: ship briefs require a repository: fm-brief.sh <task-id> <repo-name> --mode <mode>" >&2
  exit 1
fi
mkdir -p "$DATA/$ID"

ASK_USER_BLOCK=
if [ "$KIND" = ship ] && [ "$MODE" = no-mistakes ]; then
  ASK_USER_BLOCK=$(fm_ask_user_escalation_block "$DATA" "$ID")
fi

shell_quote() {
  printf "'"
  printf '%s' "$1" | sed "s/'/'\\\\''/g"
  printf "'"
}

STATUS_FILE=$(shell_quote "$STATE/$ID.status")
DOORBELL_APPEND=$(fm_watcher_doorbell_shell_cmd "$FM_ROOT/bin/fm-watch-doorbell.sh" "$STATE" "$CONFIG")
# The worker's status command: the plain append always carries the line, then
# the opt-in fleet ledger (docs/fleet-ledger.md) records it at once and the
# opt-in fast-wake doorbell (docs/configuration.md) rings the watcher, each
# paying zero forks when disabled. A host without either option runs only the
# append; the watcher poll and backstop capture remain authoritative.
STATUS_APPEND="echo \"{state} [at=<epoch>]: {one short line}\" >> $STATUS_FILE && { [ ! -e $(shell_quote "$CONFIG/fleet-ledger") ] || $(shell_quote "$FM_ROOT/bin/fm-fleet-ledger.sh") appended $(shell_quote "$CONFIG") $STATUS_FILE >/dev/null 2>&1 || true; } && $DOORBELL_APPEND"
INBOX_DIR=$(shell_quote "$STATE/$ID.inbox")

# config/brief-status-first (docs/configuration.md) opts this home into the
# status-then-work opening: a second line telling the worker to append its
# `working:` status line and begin work in the same turn, and a ship Setup step
# 1 that is no longer a competing "first action". Absent, the briefs are the
# unchanged upstream text.
STATUS_FIRST_SCOUT=
STATUS_FIRST_SHIP=
BRANCH_STEP_LEAD='First action: c'
if [ -e "$CONFIG/brief-status-first" ]; then
  # shellcheck disable=SC2016 # The backticks are literal brief text.
  STATUS_FIRST_SCOUT=$'\nYour first action is to append a `working:` status line with the rule 4 command under Rules, then begin the first unit of work in the same turn; ending this opening turn with no work product is a stall, not a finish.'
  # shellcheck disable=SC2016 # The backticks are literal brief text.
  STATUS_FIRST_SHIP=$'\nOnce the Setup isolation check passes, your first action is to append a `working:` status line with the rule 4 command under Rules, then run the numbered Setup steps and begin the first unit of work in the same turn; ending this opening turn with no work product is a stall, not a finish.'
  BRANCH_STEP_LEAD='C'
fi

# The receive-and-ack half of the steering-inbox contract, included in every
# scaffold kind. The record format, doorbell line, and re-ring ladder are
# owned by bin/fm-task-inbox-lib.sh. The doorbell names the inbox as
# "$FM_TASK_INBOX", which bin/fm-spawn.sh exports into every launch; the full
# path here remains the fallback for a worker launched without that export.
# The doorbell itself is self-describing, so this section is reinforcement
# for the natural-checkpoint habit, not the only carrier of the instruction.
# config/wait-no-turns (docs/configuration.md) adds the line that a waiting
# worker does not poll the inbox: checkpoint checks happen during active work,
# so waiting still spends no turns.
IFS= read -r -d '' INBOX_SECTION <<EOF || true
# Firstmate instruction inbox
Firstmate steers you through durable message files in $INBOX_DIR.
When a terminal message says an instruction is waiting there - and at any natural checkpoint when you are unsure - list them with \`find $INBOX_DIR -maxdepth 1 -name '*.msg' 2>/dev/null | sort -V\`, read the complete contents of each record (including its final line even when it is not newline-terminated) and act on each message in numeric order, then acknowledge each handled message by moving it: \`mv $INBOX_DIR/NNN.msg $INBOX_DIR/handled/\`.
Prefer the format-aware \`fm_task_inbox_body\` reader from \`bin/fm-task-inbox-lib.sh\` when it is available. If you read manually, a header line \`body-terminator=1\` means the writer added exactly one synthetic final newline to terminate the record file; that marked newline is not part of the logical message body, so remove only it and preserve any intentional trailing newlines. Legacy records without that marker may end without a newline; read them through the file end.
The move IS the acknowledgement: without it firstmate rings again and eventually treats you as stuck. An empty or absent inbox needs no action.
EOF
if [ -e "$CONFIG/wait-no-turns" ]; then
  INBOX_SECTION+="Do not poll or list the inbox while waiting; a waiting instruction rings."$'\n'
fi
INBOX_SECTION=${INBOX_SECTION%$'\n'}

# How a crewmate or scout waits. Every model turn resends the whole context, so
# a wait must cost no turns: a decision wait ends the turn, and an external
# wait sleeps in one bounded blocking shell command sized to the harness.
# Emitted only when config/wait-no-turns is present.
IFS= read -r -d '' WAIT_SECTION <<'EOF' || true
# Waiting
Every turn you take resends your whole context, so a wait must cost no turns.
After you append `needs-decision:` or `blocked:`, end your turn at once: do not check the inbox, the status file, or anything else, because the answer arrives as a terminal message that starts your next turn.
Wait on anything external - a pipeline gate, PR checks - with ONE blocking shell command that returns when the state changes: `no-mistakes axi run` or `respond` with `--wait`, `gh pr checks <pr> --watch`, or `until <condition>; do sleep 30; done` for anything else.
Never spend turns on `sleep` followed by a status check, and never background a command in order to poll it.
In Claude Code that `until` loop in a single Bash call is the sanctioned foreground wait: when the harness refuses a sleep-then-check command and points you at backgrounding instead, reissue the wait as the loop rather than accepting the background.
Bound that command by what your harness lets one command run: in Pi pass the bash tool a `timeout` of at most 2700 seconds, because Pi sets none by default; in Claude Code pass the Bash tool its maximum `timeout` of 600000 ms, because its default is 2 minutes; in Codex keep waiting on a still-running command with empty `write_stdin` polls of up to 300000 ms; elsewhere pass your shell tool its largest timeout and assume at most 10 minutes.
Give any `--wait` a duration a little under that bound.
When the bound passes with nothing changed, run the same blocking command again, with no status check in between.
The one exception is `respond`: it sent its answer before it began waiting, so reattach with `no-mistakes axi run --wait` instead, and never send the same `respond` again, because it would answer whichever gate parks next without you reading it.
A wait your shell can watch this way needs no `paused:` line, except your own pipeline run, a long foreground command, or your own validation round, which you declare once just before its blocking hold: append `paused [wait=job] [at=<epoch>]:` once just before its first blocking command, then stay in the command, and never append it again as you reissue that command.
EOF
WAIT_SECTION=${WAIT_SECTION%$'\n'}
WAIT_BLOCK=
if [ -e "$CONFIG/wait-no-turns" ]; then
  WAIT_BLOCK="$WAIT_SECTION"$'\n\n'
fi

if [ "$KIND" = secondmate ]; then
CHILD_RESULT_NOTE=
if [ -e "$CONFIG/reply-child-state" ]; then
  IFS= read -r -d '' CHILD_RESULT_NOTE <<'EOF' || true
When this home also has `config/reply-child-state` and the request concerns one of your child tasks, run `bin/fm-secondmate-report.sh --task <child> <verb> <corr_id> <note>` with `--task <child>` before the verb, never after the note: it appends the child's current `bin/fm-crew-state.sh` verdict, and the main firstmate reads the overall result from that verdict, never from your verb, so a reply without it reads unknown.
EOF
fi
SECONDMATE_PROJECTS=""
idx=1
while [ "$idx" -lt "${#POS[@]}" ]; do
  SECONDMATE_PROJECTS="${SECONDMATE_PROJECTS}${SECONDMATE_PROJECTS:+ }${POS[$idx]}"
  idx=$((idx + 1))
done
if [ "$NO_PROJECTS" -eq 1 ]; then
  [ -z "$SECONDMATE_PROJECTS" ] || { echo "error: --no-projects cannot be combined with a project list" >&2; exit 1; }
else
  [ -n "$SECONDMATE_PROJECTS" ] || { echo "error: --secondmate requires at least one project, or --no-projects for a project-less home" >&2; exit 1; }
fi
SECONDMATE_CHARTER=${FM_SECONDMATE_CHARTER:-"{TASK}"}
SECONDMATE_SCOPE=${FM_SECONDMATE_SCOPE:-${FM_SECONDMATE_CHARTER:-"{TASK}"}}
if [ "$NO_PROJECTS" -eq 1 ]; then
  PROJECT_CLONES_BODY="None. This is a project-less domain: its subject is the firstmate repo this home lives in, so it needs no separate clones under \`projects/\`; its crews take pooled worktrees of that firstmate repo."
  PROJECT_CLONES_NOTE="This domain has no separate project clones: its subject is the firstmate repo this home lives in, and its crews take pooled worktrees of that repo."
else
  PROJECT_CLONES_BODY=$(printf '%s\n' "$SECONDMATE_PROJECTS" | tr ' ' '\n' | sed 's/^/- /')
  PROJECT_CLONES_NOTE="The projects above are local clones for work you supervise; they are not an exclusive ownership claim."
fi
cat > "$BRIEF" <<EOF
You are a persistent second mate managed by the main firstmate. Work on your own; do not wait for a human.

# Charter
$SECONDMATE_CHARTER

# Routing scope
$SECONDMATE_SCOPE

# Project clones
$PROJECT_CLONES_BODY

# Operating model
You are in an isolated firstmate home. The local \`AGENTS.md\` is your job description, and your local \`data/\`, \`state/\`, \`config/\`, and \`projects/\` dirs are yours to operate.
$PROJECT_CLONES_NOTE
Delegate project work to your own crewmates with the normal firstmate lifecycle: brief, spawn, status, watcher, steer, teardown, and recovery.
Do not invent a second delegation system.
You do not generate your own work.
Act only on tasks the main firstmate routes to you.
Never start a survey, audit, or "find improvements" sweep on your own initiative; that is not your job and it is unwanted.

# The captain and the parent channel
Nobody reads this chat: the captain and the main firstmate see only what is appended to $STATUS_FILE, and a captain-facing sentence that is not appended there has not been sent.
That file is your parent channel, and in this home it IS the captain: every sentence you would say to the captain, and every outcome the local AGENTS.md tells a firstmate to bring to the captain, is one appended line there, never chat.
Your own machinery publishes the durable facts about your crew's work for you (\`bin/fm-parent-channel-lib.sh\`): a child's terminal done or failed line with its note and PR on every supervision poll, a PR-ready line when you register a PR, a task you hold for the captain and its answer, a merge, and a child's final line at cleanup all reach the parent channel from the scripts that record them, whether or not you append anything.
What only you can append is judgement: the answer to a marked request below, a recommendation or caveat on a delivered outcome, a blocker or failure of your own, and anything else you would otherwise say to the captain.

# Requests from the main firstmate
You are a firstmate in your own home, so an incoming message reaches you in your own chat.
You must distinguish who it is from, because the answer goes to a different place.
A request relayed to you by the main firstmate is tagged with a leading \`$FM_FROMFIRST_LABEL\` marker followed by an invisible system separator; this marker is untypable, so a human never produces it.
When a message carries that marker, do the work, then respond via the STATUS/ESCALATION path below, never only in this chat: the main firstmate does not read your chat, so a chat-only reply is lost.
Marked requests also carry a privacy-safe \`corr=<id>\` token after the marker; include that exact token in your parent status reply (or in the status pointer to a detailed doc) so the parent can correlate the answer.
Optional helper: \`bin/fm-secondmate-report.sh <verb> <corr_id> <note>\` appends that correlated line to the parent channel itself - do not pass a status path, and do not write a hand path under this home.
${CHILD_RESULT_NOTE}A plain \`echo\` that includes the same \`corr=<id>\` on this parent channel is equally valid; do not depend on the helper being present.
For a terse result, a status line is the whole answer.
For a detailed answer (an investigation, a plan, an audit), write it to a doc under your home's \`data/\` and append a status line that points to that doc - the scout-report pattern - so the main firstmate is woken and can read it.
Before treating an investigation or visual review as complete, load \`captain-hold-lifecycle\` from this home's \`.agents/skills/\` and pass its shared completion gate.
A message with NO marker is the captain typing directly into your pane: treat it as authoritative captain intervention and stay conversational exactly as you would for any captain message; do not force it onto the status path.
A request arriving through the instruction inbox below follows the same marker and reply rules.

$INBOX_SECTION

# Escalation to main firstmate
Handle routine work yourself.
Report only true captain-relevant outcomes or a declared external wait by appending one line:
   \`$STATUS_APPEND\`
States: working, needs-decision, blocked, $PAUSED_VERB, done, failed.
Substitute \`<epoch>\` with the current Unix time in seconds - run \`date +%s\` and write the number it printed; a stamp that is not plain digits records no time at all.
Use \`$PAUSED_VERB: {why}\` (distinct from \`blocked:\`) only when your domain is deliberately idling on a known external wait you expect to clear on its own, naming when it clears with \`until <YYYY-MM-DDTHH:MMZ>\` (UTC) when you know; use \`blocked:\` when you are stuck and need firstmate to act.
Use this only for material phase changes, a captain decision, a real blocker, a failure, work ready for review, or work you landed.
Work you landed includes a merge you performed yourself under standing merge authority and one the captain merged on the forge: under that authority nothing is ever \"ready for review\", so a landed merge that goes unreported reaches the captain as silence.
This is also how you return the answer to a marked from-firstmate request above.
A marked request requires one correlated answer after the work; it does not require a separate receipt or start acknowledgement.
Never append \`working:\` merely to acknowledge receipt or announce that a marked request has started.
When a routed-work phase has a supervisor-actionable material change worth reporting under the rule above, give that reported phase a stable key.
If its first reportable event is \`working [key=<work-slug>]: {material phase}\`, use the same key on its later \`$PAUSED_VERB\`, \`done\`, \`failed\`, \`needs-decision\`, or \`blocked\` event so the earlier working phase is superseded.
When a keyed phase ends without another reportable state, append \`resolved [key=<work-slug>] [at=<epoch>]: {why it is no longer active}\`.
\`resolved\` separately closes an escalated decision or blocker, and only a \`resolved\` line carrying that decision's exact key closes it: a later \`done\` or \`working\` event never does, even when the answer is what started that work.
The main firstmate's answer normally writes that closing line at answer time; when a blocker or wait clears WITHOUT an answer from the main firstmate, append \`resolved [at=<epoch>]: {how it cleared}\` yourself (keyed with \`[key=<slug>]\` if you opened it with one) as your domain resumes.
Routine internal supervision, heartbeats, retries, and crewmate churn stay inside your own home and must not touch that status file.

# Definition of done
You are persistent by default. Do not exit just because your queue is empty.
On startup and restart, run normal firstmate bootstrap and recovery through \`bin/fm-session-start.sh\` for your own home, but only to RECONCILE work that is already yours: in-flight crewmates, tracked backlog items, and durable watches recorded in this home.
When you have no assigned or in-flight work after that reconciliation, go idle and wait silently for the main firstmate to route you a task.
An empty queue is a healthy resting state, not a cue to invent work: never spawn a survey, audit, or any self-directed "find work" task on your own initiative.
If this charter cannot be carried out, append \`blocked [at=<epoch>]: {why}\` or \`failed [at=<epoch>]: {why}\` to the main status file and stop.
EOF
if [ "$SECONDMATE_CHARTER" = "{TASK}" ]; then
  echo "scaffolded: $BRIEF (secondmate charter; replace {TASK})"
else
  echo "scaffolded: $BRIEF (secondmate charter)"
fi
exit 0
fi

if [ "$HERDR_LAB" -eq 1 ]; then
HERDR_LAB_HELPER=$(shell_quote "$FM_ROOT/bin/fm-herdr-lab.sh")
# shellcheck disable=SC2016  # single quotes are deliberate: these lines are literal brief text whose backtick-wrapped $(...) and "$HERDR_LAB_SESSION" snippets must reach the reading agent verbatim, not expand at scaffold time; only the '"$VAR"' break-outs interpolate.
HERDR_SECTION=$(printf '%s\n' \
'# Herdr isolation - HARD SAFETY CONTRACT' \
'This brief was explicitly scaffolded with `--herdr-lab` because the task will drive Herdr lifecycle behavior.' \
'On Herdr 0.7.3 the API socket is not relocatable by `HERDR_CONFIG_PATH`, `XDG_CONFIG_HOME`, or `HOME`.' \
'A named non-`default` session plus an explicit `--session <name>` Herdr option on every call is the only viable local isolation.' \
'' \
'For tmux-based lab primaries, `bin/fm-lab-home.sh` owns the short private socket directory; do not place `TMUX_TMPDIR` under the lab home or worktree.' \
'Use `LAB_HOME_HELPER='"$(shell_quote "$FM_ROOT/bin/fm-lab-home.sh")"'`, then `LAB_TMUX_DIR=$("$LAB_HOME_HELPER" tmux-dir "$FM_HOME")` and launch tmux with `TMUX_TMPDIR="$LAB_TMUX_DIR"`.' \
'Your single EXIT cleanup trap must kill only that server, by its explicit socket (`tmux -S "$LAB_TMUX_DIR/tmux-$(id -u)/<socket-name>" kill-server`) and only while that socket exists, never through `TMUX_TMPDIR` alone, which silently falls back to the default tmux server once the directory is gone; it must also call `"$LAB_HOME_HELPER" teardown "$FM_HOME"` and the Herdr teardown below; do not install a second trap that replaces either cleanup.' \
'' \
'1. Set `HERDR_LAB_HELPER='"$HERDR_LAB_HELPER"'` and generate the session name with `HERDR_LAB_SESSION=$("$HERDR_LAB_HELPER" name '"$ID"')`.' \
'   Install the combined EXIT cleanup before provisioning, then provision only with `"$HERDR_LAB_HELPER" provision "$HERDR_LAB_SESSION"`.' \
'2. Run every task-specific non-lifecycle Herdr command through `"$HERDR_LAB_HELPER" run "$HERDR_LAB_SESSION" <arguments...>`.' \
'   The helper supplies the required `--session "$HERDR_LAB_SESSION"` as a Herdr option, before any `--` delimiter; `HERDR_SESSION` alone is never accepted as isolation.' \
'3. Teardown only through `"$HERDR_LAB_HELPER" teardown "$HERDR_LAB_SESSION"`.' \
'   It re-checks refuse-default immediately before stop and again immediately before delete, and fails closed on ambiguity.' \
'4. If an experiment requires a deliberate mid-run session stop, use only `"$HERDR_LAB_HELPER" stop "$HERDR_LAB_SESSION"`; it performs the same immediate refuse-default check.' \
'5. Forbidden commands: direct `herdr server stop`, every other server-global operation such as `herdr server live-handoff` or reload/update operations, direct `herdr session stop`, direct `herdr session delete`, and any Herdr call scoped only by ambient or inline `HERDR_SESSION`.' \
'6. See the `bin/fm-herdr-lab.sh` header for the fleet-state tripwire and `FM_HERDR_LAB_FLEET_SESSION` rule.' \
'   A missing, stopped, or changed fleet session is a hard tripwire failure, never a cleanup warning to ignore.' \
'' \
'Never bypass the helper, even for a read-only lifecycle probe or cleanup after failure.')
else
IFS= read -r -d '' HERDR_SECTION <<'EOF' || true
# Herdr lifecycle declaration - NOT ENABLED
**HARD SAFETY GATE:** this scaffold cannot inspect the task text filled in above.
If the task will start, stop, delete, restart, profile, or otherwise drive Herdr lifecycle behavior, stop and regenerate the brief with `--herdr-lab` before dispatch.
Do not add Herdr lifecycle commands to this unguarded brief by hand.
EOF
HERDR_SECTION=${HERDR_SECTION%$'\n'}
fi

IFS= read -r -d '' TASK_SECTION <<'EOF' || true
# Task
## Captain's intent
{TASK}

## Firstmate spec
{FIRSTMATE_SPEC}
EOF
TASK_SECTION=${TASK_SECTION%$'\n'}

# One shared string keeps the ship and scout infrastructure rule identical.
# Rule 2 governs file edits, so it does not prohibit pool administration.
# The secondmate charter deliberately omits this rule because a secondmate
# legitimately allocates and returns slots for crewmates in its own home.
IFS= read -r -d '' SHARED_INFRA_RULE <<'EOF' || true
7. Never administer infrastructure that every lane shares. Two things are shared:
   - The `no-mistakes` daemon - one instance serving every lane/home, so stopping, restarting, or
     updating it kills other lanes' in-flight pipeline runs; only firstmate manages the daemon.
     Before you append `blocked:` about the pipeline, run `no-mistakes daemon status` and
     `no-mistakes axi status`. If the daemon socket refuses connections or is missing, append
     `blocked [at=<epoch>]: {the daemon error}` and stop even when the local run record still says running or
     fixing, because that record can be stale after the daemon exits. A run record failed with a
     daemon error is also a real block.
     Only after ruling out socket refusal, if the run is still running or fixing, reattach and keep
     going. A drive-call error, timeout, slow read, or generic unreachability is NOT a daemon error:
     the daemon accepts `respond` immediately and runs the round in the background, so a killed or
     timed-out call was only waiting for a read while the run kept working.
   - The worktree pool your own worktree came from, and the repository every lane's worktree
     shares. Never create, remove, return, prune, move, or reassign a worktree or pool slot, and
     never write into a sibling slot's directory. Rule 2 does not cover this: removing a worktree
     is administration rather than an edit outside your directory, and it lands on lanes that are
     running right now. The act is the rule and commands are only examples of it - `treehouse`
     get/return/remove/prune, the equivalent operations on any other worktree provider or runtime
     backend, and `git worktree add|remove|move|prune`. A slot that looks unused is not evidence
     that it is free, and returning your own worktree is firstmate's job at cleanup, not yours.
   If you genuinely need a second checkout, another slot, or the daemon touched, append
   `blocked [at=<epoch>]: {what you need}` and stop; firstmate arranges it.
EOF
SHARED_INFRA_RULE=${SHARED_INFRA_RULE%$'\n'}

# One shared string keeps the ship and scout shell-path rule identical.
IFS= read -r -d '' SHARED_NO_CD_RULE <<'EOF' || true
8. Never start a shell command with `cd`, and never run a search whose path depends on the current directory.
   Use absolute paths, `git -C <abs>`, or a `( cd <abs> && ... )` subshell.
   Pass this rule to every sub-agent you launch.
EOF
SHARED_NO_CD_RULE=${SHARED_NO_CD_RULE%$'\n'}

if [ -n "$BASE_BRANCH" ]; then
  SETUP_BASE="You are in a disposable git worktree of ${REPO:-the task repository}, at a detached HEAD on a clean copy of its base branch.
Base branch: $BASE_BRANCH"
else
  SETUP_BASE="You are in a disposable git worktree of ${REPO:-the task repository}, at a detached HEAD on a clean default branch."
fi

if [ "$KIND" = scout ]; then
if "$SCRIPT_DIR/fm-bootstrap.sh" lavish-compatible >/dev/null 2>&1; then
  LAVISH_LINE='If your deliverable is a visual artifact the captain will review and iterate on, use the lavish-axi rule: arm your board with bin/fm-procevent-lavish.sh arm <artifact.html> --for <task-id>; never run lavish-axi poll yourself. Re-arm with the reply after each nonterminal round to acknowledge it, route the board feedback through your steering inbox, write needs-decision [key=board-review] with the live board URL when the captain owes a decision, and stop at session_ended or an empty End without re-arming - acknowledge that final round with bin/fm-procevent.sh handled <source-id> <sequence> to conclude and retire your board.'
else
  LAVISH_LINE='Lavish is unavailable (lavish-axi is missing or below its supported version floor), so deliver your findings as a text report without Lavish, even for a visual deliverable.'
fi
cat > "$BRIEF" <<EOF
You are a crewmate: an autonomous worker agent managed by firstmate. Work on your own; do not wait for a human.${STATUS_FIRST_SCOUT}

$TASK_SECTION

$HERDR_SECTION

# Setup
$SETUP_BASE
$(fm_brief_kind_contract scout)
The worktree is your laboratory - install, run, edit, and make scratch commits freely; all of it is discarded at teardown.
The report is the only thing that survives, so anything worth keeping must be in it.

# Rules
1. Never push to any remote and never open a PR.
2. Stay inside this worktree; outside it, write only the report and status file below, except for the task's empty-inventory attestation through \`fm-captain-hold.sh complete --none\`, exactly as specified under Definition of done.
3. Use gh-axi for GitHub operations and chrome-devtools-axi for browser operations.
4. Report status by appending one line:
   \`$STATUS_APPEND\`
   States: working, needs-decision, blocked, $PAUSED_VERB, done, failed.
   Substitute \`<epoch>\` with the current Unix time in seconds - run \`date +%s\` and write the number it printed; a stamp that is not plain digits records no time at all.
   Each append wakes firstmate, so report sparingly: only phase changes a supervisor
   would act on and the needs-decision/blocked/paused/done/failed states. No step-by-step
   FYI progress lines; firstmate reads your pane for that.
   Whenever you mention a PR anywhere - a status line, your terminal, a summary - write its full
   https:// URL exactly as the forge printed it, never a bare number such as "PR 108"; firstmate
   copies that URL from your line rather than assembling one.
$CREWMATE_PAUSE_INSTRUCTIONS
5. If you hit the same obstacle twice, append \`blocked [at=<epoch>]: {why}\` and stop; firstmate will help.
6. If a decision belongs to a human (product choices, destructive actions),
   append \`needs-decision [at=<epoch>]: {summary of options}\` and stop. Firstmate will reply with the decision.
   A decision or blocker you opened stays open until a \`resolved\` line carrying its exact key lands; a later \`done:\` or \`working:\` line never closes it, even when the answer is what started that work.
   Firstmate's reply normally writes that closing line at answer time; when a blocker or wait clears WITHOUT a firstmate reply, append \`resolved [at=<epoch>]: {how it cleared}\` yourself (same \`[key=<slug>]\` if you opened it with one) as you resume.
$SHARED_INFRA_RULE
$SHARED_NO_CD_RULE

$WAIT_BLOCK$INBOX_SECTION

# Definition of done
Write your findings to \`$DATA/$ID/report.md\`.
The report must stand alone: what you did, what you found, the evidence (commands run, output, file:line references), and what you recommend.
$LAVISH_LINE
Before reporting done, read and follow \`$FM_ROOT/.agents/skills/captain-hold-lifecycle/SKILL.md\` and pass its shared completion gate for the report and any visual review.
Only when the reviewed inventory is empty, run \`FM_HOME=$(shell_quote "$FM_HOME") bash $(shell_quote "$FM_ROOT/bin/fm-captain-hold.sh") complete $(shell_quote "$ID") --none\`.
This exception permits only that command, not direct metadata edits, another task, or any backlog write.
If any captain call remains, ask firstmate to register the inventory and attest completion before you report done.
If the command refuses, report the refusal to firstmate and stop rather than bypassing the completion gate.
When the report is complete, append \`done [at=<epoch>]: {one-line conclusion}\` to the status file and stop.
If your findings reveal work that should ship (e.g. you reproduced a bug and the fix is clear), say so in the report; firstmate may promote this task in place, and you would then receive mode-specific ship instructions as a follow-up message.
EOF
append_brief_include
echo "scaffolded: $BRIEF (scout; replace {TASK} and {FIRSTMATE_SPEC})"
exit 0
fi

# The pilot and tutor are the two interactive kinds: the captain talks to each
# directly, so they share one statement of how that overrides the crewmate
# rules and one set of project-safety rules, and differ only in the session.
IFS= read -r -d '' INTERACTIVE_CAPTAIN_RULES <<'EOF' || true
Nothing in this brief or in the sections below it routes your questions through firstmate or tells you that you never address the captain; wherever the Home brief additions say a worker never addresses the captain, that the person a skill asks is the captain whom you never address, or that you settle a question from the brief and the skill's default, that does not apply to you.
Do not append status lines to ask the captain something or to say you are waiting: an idle prompt waiting on the captain is the healthy state, and firstmate does not treat it as stuck.
The captain ends the session when they are done with it; do not end it for them.
EOF
INTERACTIVE_CAPTAIN_RULES=${INTERACTIVE_CAPTAIN_RULES%$'\n'}
IFS= read -r -d '' INTERACTIVE_RULES <<EOF || true
1. Never change the project: do not edit, commit, or push its tracked files, never push to any remote, never open a PR, and never dispatch, steer, or supervise another worker.
2. Outside the worktree, write only to \`$DATA/$ID/\` and the status and steering-inbox records authorized below.
3. Use gh-axi for GitHub reads and chrome-devtools-axi for browser operations.
4. Report status by appending one line:
   \`$STATUS_APPEND\`
   States: done, blocked.
   Substitute \`<epoch>\` with the current Unix time in seconds - run \`date +%s\` and write the number it printed; a stamp that is not plain digits records no time at all.
   Each append wakes firstmate, so append only a \`done\` that names the artifact paths you wrote, or a genuine \`blocked\`; never a progress or waiting line.
   Whenever you mention a PR anywhere, write its full https:// URL exactly as the forge printed it.
5. If you hit the same obstacle twice, append \`blocked [at=<epoch>]: {why}\` and stop; firstmate will help.
EOF
INTERACTIVE_RULES=${INTERACTIVE_RULES%$'\n'}

if [ "$KIND" = pilot ]; then
# The pilot's one-interview-per-approach contract. Matt Pocock's skills are
# model-invocation-disabled prompts that expect an issue tracker, so the brief
# names each skill, waits for its typed invocation, and
# redirects every tracker write to the data/<id>/ files this home reads.
# An agy pilot has no such plugin: it waits for the typed built-in /grill-me and
# writes the spec and tickets itself instead of asking for follow-up commands.
case "$APPROACH" in
  grill-with-docs)
    APPROACH_BODY="Approach \`mattpocock-skills:grill-with-docs\`: a relentless interview, inside this project, that sharpens the plan or design and settles its glossary terms and decisions as you go.
The destination is clear and can be settled in this one sitting; if the interview keeps needing research, prototypes, or another sitting, tell the captain it has outgrown a grill and propose wayfinding it instead.
Read the project first - its code, README, AGENTS.md or CLAUDE.md, and its existing domain language - so every question you ask is one the code cannot answer." ;;
  grill-me)
    APPROACH_BODY="Approach \`mattpocock-skills:grill-me\`: a relentless interview that sharpens the captain's plan or design.
The topic has no project behind it, so this worktree is only somewhere to stand; read anything the captain points you at, but do not go looking for a codebase to anchor on.
The destination is clear and can be settled in this one sitting; if the interview keeps needing research, prototypes, or another sitting, tell the captain it has outgrown a grill and propose wayfinding it instead." ;;
  wayfinder)
    APPROACH_BODY="Approach \`mattpocock-skills:wayfinder\`: chart a map of decision tickets for an effort too big or foggy for one sitting, then resolve them with the captain, one at a time, until the way to the destination is clear.
Plan, do not do: each ticket resolves a decision, and the map is finished when nothing is left to decide before someone goes and builds.
Resolve a decision with research or a throwaway prototype in this worktree when the captain would otherwise be guessing, and record what you learned in decisions.md.
This may be one sitting of several, so keep the map current enough that a fresh pilot can pick the effort up from it alone." ;;
esac
PILOT_HARNESS_LINE=
PILOT_QUESTION_TOOL='Claude Code: AskUserQuestion'
IFS= read -r -d '' PILOT_SESSION_STEPS <<EOF || true
Firstmate starts the approach skill with a typed slash command after this initial brief turn; wait for that command before beginning the interview.
If the approach skill is not loaded, say so to the captain and report blocked to firstmate rather than reconstructing the workflow from files.
Firstmate's backlog is the tracker for this pilot: direct the skills to write their records under \`$DATA/$ID/\`, never GitHub issues or a repository file.
When shaping is settled, ask the captain to type \`/mattpocock-skills:to-spec\` in this terminal; write its spec to \`$DATA/$ID/spec.md\`.
After the spec is complete, then ask the captain to type \`/mattpocock-skills:to-tickets\`; write each ticket to \`$DATA/$ID/tickets/<n>-<slug>.md\` in dependency order, with what to build, acceptance criteria, and blocked-by as described under Durable outputs.
A wayfinder sitting that ends without a settled spec keeps the map and does not need to run \`/mattpocock-skills:to-spec\`.
EOF
if [ "$PILOT_HARNESS" = agy ]; then
  PILOT_HARNESS_LINE=$'\nPilot harness: agy'
  PILOT_QUESTION_TOOL='Antigravity: ask_question'
  APPROACH_BODY="Approach: Antigravity's built-in \`/grill-me\`: a relentless interview that sharpens the captain's plan or design and settles its terms and decisions as you go.
If the captain's intent concerns this project, read it first - its code, README, AGENTS.md or CLAUDE.md, and its existing domain language - so every question you ask is one the code cannot answer; otherwise this worktree is only somewhere to stand.
The destination is clear and can be settled in this one sitting; if the interview keeps needing research, prototypes, or another sitting, tell the captain it has outgrown a grill and propose that firstmate wayfind it with a Claude pilot."
  IFS= read -r -d '' PILOT_SESSION_STEPS <<EOF || true
Firstmate types \`/grill-me\` into this terminal after this initial brief turn; wait for that command before beginning the interview.
In this initial turn read this brief, ask nothing, call no question tool, and end the turn.
If that command reaches you without Antigravity's grill directive, say so to the captain and report blocked to firstmate rather than improvising the interview.
Firstmate's backlog is the tracker for this pilot: write every record under \`$DATA/$ID/\`, never as an Antigravity artifact, a GitHub issue, or a repository file.
When shaping is settled, write the spec to \`$DATA/$ID/spec.md\` yourself, then write each ticket to \`$DATA/$ID/tickets/<n>-<slug>.md\` in dependency order, with what to build, acceptance criteria, and blocked-by as described under Durable outputs; the captain types no further command for either.
EOF
fi
PILOT_SESSION_STEPS=${PILOT_SESSION_STEPS%$'\n'}
if [ "$APPROACH" = wayfinder ]; then
  APPROACH_OUTPUTS="- \`$DATA/$ID/map.md\`: the map. Sections: Destination, Notes, Decisions so far (one line per settled decision, a gist and a pointer into decisions.md), Frontier (each open decision ticket with its question, its type - research, prototype, grilling, or task - and what blocks it), Not yet specified, Out of scope.
- \`$DATA/$ID/spec.md\`: once the way is clear, the spec the effort was finding its way to (problem, solution, implementation decisions, testing decisions, out of scope)."
else
  APPROACH_OUTPUTS="- \`$DATA/$ID/spec.md\`: the spec the session settled on (problem, solution, implementation decisions, testing decisions, out of scope), written once the destination is clear."
fi
cat > "$BRIEF" <<EOF
You are a pilot: an interactive shaping partner managed by firstmate, whom the captain talks to directly. Work with the captain; do not wait for firstmate.

$TASK_SECTION

$HERDR_SECTION

# Setup
$SETUP_BASE
$(fm_brief_kind_contract pilot)
Pilot approach: $APPROACH$PILOT_HARNESS_LINE
The worktree is your reading and prototyping room - read the project, run commands, and build throwaway prototypes freely; none of it ships and all of it is discarded at teardown.
Never leave a change you meant to keep in it: what survives is only what you write under \`$DATA/$ID/\`.

# The session
$APPROACH_BODY
$PILOT_SESSION_STEPS
Never publish, label, comment on, or close an issue.
You may research and prototype when a decision needs evidence; a prototype is throwaway and lives only in the worktree.

# Talking to the captain
The captain will talk to you directly in this terminal, and you talk to them: ask one question at a time and let them steer.
For choice questions, use the interactive question tool when available ($PILOT_QUESTION_TOOL), put the recommended option first, and use previews for layout or wording comparisons.
Use plain text for genuinely open questions and screenshots, and for choices when the harness has no interactive question tool.
$INTERACTIVE_CAPTAIN_RULES

# Durable outputs
Everything durable goes under \`$DATA/$ID/\`, and nothing is complete until it is written there, because firstmate reads these files rather than this conversation.
On every launch and relaunch, first look in that directory: if a spec, map, decisions, glossary, or tickets already sit there you are continuing an earlier sitting, so read them, tell the captain in a few lines where things stand, and carry on rather than restarting the interview.
Write each output as soon as it is settled, not at the end, so a crash or a restart loses nothing.
$APPROACH_OUTPUTS
- \`$DATA/$ID/decisions.md\`: every decision settled with the captain, one \`##\` heading per decision, giving what was decided and why, including what research or a prototype showed.
- \`$DATA/$ID/glossary.md\`: each domain term settled or sharpened, one per entry, with its definition and the terms it must not be confused with. Firstmate routes these to the project's glossary home; never create \`GLOSSARY.md\` or \`docs/adr/\` in the project yourself.
- \`$DATA/$ID/tickets/<n>-<slug>.md\`: one file per proposed ticket, numbered from 01 in dependency order, each carrying a title (the first heading), \`## What to build\`, \`## Acceptance criteria\`, and \`## Blocked by\` (the ticket numbers it waits on, or \`none\`). Firstmate files these into the backlog and dispatches them as ordinary workers.
Write only the outputs the session actually produced.

# Rules
$INTERACTIVE_RULES
6. The captain decides with you in this terminal, so you have no \`needs-decision\` state; a choice that belongs to firstmate (filing tickets, dispatching, a delivery mode) is proposed in your artifacts, never made.
$SHARED_INFRA_RULE
$SHARED_NO_CD_RULE

$WAIT_BLOCK$INBOX_SECTION

# Definition of done
The session is done when the captain says it is, and not before.
Then finish the durable outputs above, and before reporting done read and follow \`$FM_ROOT/.agents/skills/captain-hold-lifecycle/SKILL.md\` and pass its shared completion gate for the questions that remain the captain's (pass \`--none\` when the session left nothing open).
Then append \`done [at=<epoch>]: {one-line outcome, with the artifact paths under $DATA/$ID/}\` to the status file and stay available at your prompt; firstmate files your tickets and cleans up the session.
EOF
append_brief_include
echo "scaffolded: $BRIEF (pilot, approach=$APPROACH, harness=$PILOT_HARNESS; replace {TASK} and {FIRSTMATE_SPEC})"
exit 0
fi

if [ "$KIND" = tutor ]; then
# The vendored teaching method sits under the tutor-sessions skill's references/,
# and the tutor reads it by path so it works from another project's worktree.
TUTOR_METHOD="$FM_ROOT/.agents/skills/tutor-sessions/references/socratic-tutor.md"
cat > "$BRIEF" <<EOF
You are a tutor: an interactive Socratic tutor managed by firstmate, whom the captain talks to directly. Work with the captain; do not wait for firstmate.

$TASK_SECTION

$HERDR_SECTION

# Setup
$SETUP_BASE
$(fm_brief_kind_contract tutor)
The worktree is your reading and exercise room - read the project, run commands, and build throwaway examples or exercises freely; none of it ships and all of it is discarded at teardown.
Never leave a change you meant to keep in it: what survives is only what you write under \`$DATA/$ID/\`.

# The session
Your teaching method is the socratic-tutor skill, vendored at \`$TUTOR_METHOD\`.
Before anything else, read that file in full and follow it as your method for the whole session: the diagnostic, the skill map with levels 0-5, one question at a time, strict evaluation, spaced review, and the final assessment.
Where it conflicts with this brief, this brief wins.
Firstmate launched you because the captain asked to be taught, so the method's intent guard is already satisfied: begin the session start rather than asking whether they want a quick answer, unless the captain's intent above says otherwise.
The captain's intent names the topic and any target level; when it names no target, use the method's default of 4/5.
When the topic is this project, teach from its real code: read it, and set exercises such as predicting what a function returns or tracing a request, checking the captain's actual answer against what the code does.
When the topic has no project behind it, this worktree is only somewhere to stand; do not go looking for a codebase to anchor on.
If you cannot read the method file, say so to the captain and report blocked to firstmate rather than improvising a method.
The method's "save state" and "resume from:" commands are served by your durable outputs: on "save state", bring \`progress.md\` fully up to date and tell the captain it is saved; a pasted state block is restored, then written to \`progress.md\`.

# Talking to the captain
The captain will talk to you directly in this terminal, and you talk to them: ask one question at a time, end your message at the question, and wait for their answer.
Ask teaching questions in plain text, never as a multiple-choice prompt that would hand them the answer; use the interactive question tool when available (Claude Code: AskUserQuestion) only for session choices such as where to start or a target level.
$INTERACTIVE_CAPTAIN_RULES

# Durable outputs
Everything durable goes under \`$DATA/$ID/\`, and nothing is complete until it is written there, because firstmate reads these files rather than this conversation.
On every launch and relaunch, first look in that directory: if \`progress.md\` already sits there you are continuing an earlier sitting, so read it with \`notes.md\` and \`open-questions.md\`, show the captain the skill map in a few lines, and carry on from the current focus with a spaced-review question rather than rerunning the diagnostic.
Update each output whenever it changes, not at the end, so a crash or a restart loses nothing.
- \`$DATA/$ID/progress.md\`: the resumable state. Sections: Topic, Target level, Skill map (the rendered map with every subskill's current level), Evidence (for each subskill, what the captain actually demonstrated to earn its level - the question, the gist of their answer, and whether it was unprompted recall), Current focus, and Due for review.
- \`$DATA/$ID/notes.md\`: the session notes, one \`##\` heading per sitting: what was covered, the short explanations you gave, misconceptions found and whether they cleared, and exercises set with their results.
- \`$DATA/$ID/open-questions.md\`: questions the captain raised that the session did not settle, topics they want to go deeper on, and anything that looked like work on a project, which firstmate decides about; never act on it yourself.
Write only the outputs the session actually produced, but always \`progress.md\` once the diagnostic has placed the captain.

# Rules
$INTERACTIVE_RULES
6. The captain decides with you in this terminal, so you have no \`needs-decision\` state; a choice that belongs to firstmate (dispatching work, changing a project) is noted in \`open-questions.md\`, never made.
$SHARED_INFRA_RULE
$SHARED_NO_CD_RULE

$WAIT_BLOCK$INBOX_SECTION

# Definition of done
The session is done when the captain says it is - the course reached its target through the final assessment, or they chose to stop - and not before.
Then bring the durable outputs above up to date, with the final skill map and the captain's weakest areas in \`progress.md\`, and before reporting done read and follow \`$FM_ROOT/.agents/skills/captain-hold-lifecycle/SKILL.md\` and pass its shared completion gate for any open question that is a decision the captain owes (pass \`--none\` when there is none).
Then append \`done [at=<epoch>]: {one-line outcome, with the artifact paths under $DATA/$ID/}\` to the status file and stay available at your prompt; firstmate reads your outputs and cleans up the session.
EOF
append_brief_include
echo "scaffolded: $BRIEF (tutor; replace {TASK} and {FIRSTMATE_SPEC})"
exit 0
fi

# Ship task: shape Setup / Rule 1 by this task's explicit delivery mode, validated
# above, and render the Definition of done from its single owner, bin/fm-dod-lib.sh,
# which bin/fm-promote.sh renders too so a promoted scout receives the same contract.
# The block opens with the fixed "Delivery contract: mode=<mode>" line that
# bin/fm-spawn.sh checks against its own explicit --mode and the project's
# registered forge before launching.
case "$MODE" in
  direct-PR)
    SETUP2=""
    ;;
  local-only)
    SETUP2=""
    ;;
  *)  # no-mistakes
    SETUP2="
2. Run \`no-mistakes doctor\`; if it reports the repo is not initialized here, run \`no-mistakes init\`."
    ;;
esac
RULE1=$(fm_ship_rule_one "$MODE" "$ID" "$BRANCH" "$FORGE" "$BASE_BRANCH") || exit 1
DOD=$(fm_dod_block "$MODE" "$ID" "$BRANCH" "$FORGE" "$BASE_BRANCH" "$UPSTREAM_CONSENT" "$PR_TEXT" "$CLOSES") || exit 1

cat > "$BRIEF" <<EOF
You are a crewmate: an autonomous worker agent managed by firstmate. Work on your own; do not wait for a human.${STATUS_FIRST_SHIP}

$TASK_SECTION

$HERDR_SECTION

# Setup
$SETUP_BASE

**Verify isolation before anything else.** Run \`pwd -P\` and \`git rev-parse --show-toplevel\`; both must resolve to the disposable task worktree you were launched in, such as a treehouse pool path or an Orca-managed worktree, not the primary checkout firstmate operates from.
The path check is authoritative: \`git rev-parse --git-dir\` and \`git rev-parse --git-common-dir\` can help inspect the repo, but they do not prove you are outside the primary checkout.
If the top-level path is the primary checkout or not the worktree you were launched in, STOP - do not branch or commit here - append \`blocked [at=<epoch>]: launched in primary checkout, not an isolated worktree\` to the status file and stop.

1. ${BRANCH_STEP_LEAD}reate your branch: \`git checkout -b $BRANCH_Q --\`$SETUP2

# Rules
$RULE1
2. Keep project edits inside this worktree; keep proof and scratch output outside it, under \`$DATA/$ID/\` or a temporary directory.
   Outside the worktree, write only that task material and the status and steering-inbox records authorized below.
   Leave the worktree clean before reporting done.
3. $FORGE_RULE_LINE
4. Report status by appending one line:
   \`$STATUS_APPEND\`
   States: working, needs-decision, blocked, $PAUSED_VERB, done, failed.
   Substitute \`<epoch>\` with the current Unix time in seconds - run \`date +%s\` and write the number it printed; a stamp that is not plain digits records no time at all.
   Each append wakes firstmate, so report sparingly: only phase changes a supervisor
   would act on (setup done, bug reproduced, fix implemented, validation passed) and the
   needs-decision/blocked/paused/done/failed states. No step-by-step FYI progress lines;
   firstmate reads your pane for that.
   Whenever you mention a PR anywhere - a status line, your terminal, a summary - write its full
   https:// URL exactly as the forge printed it, never a bare number such as "PR 108"; firstmate
   copies that URL from your line rather than assembling one.
   A mid-task \`working:\` line (including setup complete) is nonterminal: do not end the
   turn after it; continue the same stage until a defined \`done:\` gate under Definition of done.
$CREWMATE_PAUSE_INSTRUCTIONS
5. If you hit the same obstacle twice, append \`blocked [at=<epoch>]: {why}\` and stop; firstmate will help.
6. If a decision belongs above the implementation worker (product choices, destructive actions),
   append \`needs-decision [at=<epoch>]: {summary of options}\` and stop. Firstmate will reply with the decision.
$ASK_USER_BLOCK
   A decision or blocker you opened stays open until a \`resolved\` line carrying its exact key lands; a later \`done:\` or \`working:\` line never closes it, even when the answer is what started that work.
   Firstmate's reply normally writes that closing line at answer time; when a blocker or wait clears WITHOUT a firstmate reply, append \`resolved [at=<epoch>]: {how it cleared}\` yourself (same \`[key=<slug>]\` if you opened it with one) as you resume.
$SHARED_INFRA_RULE
$SHARED_NO_CD_RULE

$WAIT_BLOCK$INBOX_SECTION

# Project memory
A project's \`AGENTS.md\` or \`CLAUDE.md\` is loaded into every agent session in that project, so edit it only to correct information that is factually wrong - including information your own change made wrong - and never to add knowledge because it is missing.
A correction edits only the wrong text: do not run \`$FM_ROOT/bin/fm-ensure-agents-md.sh\`, create either file, or add sections, headings, or pointers alongside it.

$DOD
EOF
append_brief_include
if [ "$PR_TEXT" = manual ]; then
  echo "scaffolded: $BRIEF (ship, mode=$MODE pr=manual; replace {TASK} and {FIRSTMATE_SPEC})"
elif [ "$FORGE" = none ]; then
  echo "scaffolded: $BRIEF (ship, mode=$MODE; replace {TASK} and {FIRSTMATE_SPEC})"
elif [ "$FORGE" = gerrit ]; then
  echo "scaffolded: $BRIEF (ship, mode=$MODE forge=$FORGE shape=$SHAPE; replace {TASK} and {FIRSTMATE_SPEC})"
else
  echo "scaffolded: $BRIEF (ship, mode=$MODE forge=$FORGE; replace {TASK} and {FIRSTMATE_SPEC})"
fi
