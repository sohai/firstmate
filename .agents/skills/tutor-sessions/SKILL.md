---
name: tutor-sessions
description: Load when the captain asks to be taught, tutored, quizzed, or drilled on a topic, or to master one, before launching a tutor, when a tutor reports done or blocked or a tutor endpoint stops, and before starting a later tutoring sitting from saved progress.
user-invocable: false
metadata:
  internal: true
---

# Tutor sessions

A tutor is an interactive Socratic tutoring session the captain holds directly with a worker in its own terminal.
`AGENTS.md` hard rule 4 and section 7 own the contract; `bin/fm-brief.sh --tutor` owns the brief the tutor reads; this skill owns the decisions around it.
A tutor reads the project, teaches the captain by asking questions, and may build throwaway exercises, but never changes the project, pushes, opens a PR, or dispatches work.
Everything durable goes into `data/<id>/`, and firstmate reads it when the captain is done.
Supervision, relaunch, and cleanup treat a tutor exactly like a pilot (`pilot-sessions`); only the session and its outputs differ.

## When to launch one

Launch a tutor when the captain asks to be taught, tutored, quizzed, or drilled on a topic, or helped to master it: an ongoing teaching session, not an answer.
Answer a one-off "explain X" or "what is X" yourself or through a scout; when it is unclear which the captain wants, ask one short question before launching.
Intake resolves the project as for any task: host the tutor in the project the topic is about, so it can set exercises on the real code.
When the topic has no project behind it, host the tutor in the firstmate repository: its copy is only somewhere to stand.

## Launching

1. File the backlog item first: `bin/fm-tasks-axi.sh add <id> "<title>" --kind tutor`.
2. Scaffold with `bin/fm-brief.sh <id> <repo> --tutor`, adding `--base-branch` only for a named branch.
   Fill `## Captain's intent` with the captain's own ask - the topic and any target level or scope they named - and `## Firstmate spec` with only the build instructions the ask needs, as section 11 requires of any brief.
   For a later sitting, say in the intent which saved progress it continues.
3. Resolve the tutor's profile through `AGENTS.md` section 4 intake like any worker's: when `config/crew-dispatch.json` exists, run `bin/fm-dispatch-resolve.sh` on the written brief, which tags it as a tutor session, and take the matched rule's concrete harness, model, and effort from its `clear` answer or from the full intake on any other outcome.
   Choose a harness that `fm_control_harness_supports_kind` in `bin/fm-control-lib.sh` permits for tutors and that the selected backend supports.
   Without a dispatch file, choose an explicit model and effort under section 4's effort policy.
4. Load `harness-adapters`, then spawn with `bin/fm-spawn.sh <id> <project-dir> --tutor --harness <harness> --model <model> --effort <effort>`, taking no delivery flags.
   With a dispatch file, spawn refuses a tutor that lacks any of the three, exactly as it refuses a pilot.
   When the home declares `config/claude-accounts` or `config/codex-accounts`, a Claude or Codex tutor also passes `--account <entry>`, chosen under `quota-array-dispatch` like any worker's.
5. Tell the captain which terminal tab the tutor is in and that they can switch to it and start; its first move is a short diagnostic.
   A tutor, like any worker, takes a worktree place against `config/project-capacity`.

## While it runs

A tutor waiting at its prompt for the captain is healthy: do not steer it, read its chat, or act on its silence.
It appends a status line only for `done` (naming its artifact paths) or a genuine `blocked`; answer a blocker like any worker's.
A tutor whose agent has exited or crashed is still reported; recover it exactly as a crashed pilot, through `stuck-crewmate-recovery` and then `bin/fm-control.sh <id> relaunch --note "..."`, which resumes from its `data/<id>/progress.md` because the tutor's brief starts every launch by reading it.
On T3 Code there is no relaunch: follow that skill's T3 thread recovery instead.
When the captain changes or adds an ask mid-session, append their words to the brief's `## Captain's intent` as `AGENTS.md` section 7 says; they are already telling the tutor directly.

## When it reports done

Read what the tutor wrote under `data/<id>/`, then give the captain the outcome in their terms: where they ended on the skill map against the target, their weakest areas, and what stays open.

- `progress.md`: the final skill map and the evidence behind each level; it is the record a later sitting resumes from.
- `notes.md`: what each sitting covered and the misconceptions it found.
- `open-questions.md`: what the captain wants to go deeper on, and anything that looked like project work.
  Project work noted there is evidence, not authorization: raise it with the captain and route it through section 7 intake only on their word.

A decision the captain owes that the tutor inventoried through `captain-hold-lifecycle` is relayed as the captain's call.
Clean up with `bin/fm-teardown.sh <id>` once the outcome is relayed: it requires `progress.md` and the completion gate, treats the worktree as scratch, and keeps `data/<id>/`.

## A later sitting

A restart must be a non-event: the saved `progress.md` is the state, never the old tutor's conversation.
Start the next sitting as a fresh tutor with a new task id and a copy of the saved records: scaffold its brief, then copy `progress.md`, `notes.md`, and `open-questions.md` from the earlier `data/<id>/` into `data/<new-id>/` before spawning.
The new tutor reads them first, shows the captain the skill map, and resumes with spaced review rather than a new diagnostic.

## The vendored method

The teaching method is Jane Street's `socratic-tutor` skill, vendored at [`references/socratic-tutor.md`](references/socratic-tutor.md) from `github.com/janestreet/agent_skills` (`socratic-tutor/SKILL.md`, commit `45a7e47ad18b692e0df94df5619bc38b482f3d51`) under the MIT license in [`references/LICENSE-socratic-tutor`](references/LICENSE-socratic-tutor).
The only change from upstream is em dashes replaced with plain dashes; to update it, copy the new upstream file the same way and record its commit here.
It sits under `references/` rather than as its own skill so firstmate never answers a "teach me" itself: only a tutor worker reads it, by the path its brief names.
