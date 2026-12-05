---
name: pilot-sessions
description: Load when the captain asks to grill, interview, shape, spec, or wayfind something, before launching a pilot, when a pilot reports done or blocked or a pilot endpoint stops, before filing a pilot's proposed tickets or glossary terms, and before starting a later wayfinder sitting from a saved map.
user-invocable: false
metadata:
  internal: true
---

# Pilot sessions

A pilot is one of the two workers the captain talks to directly (a tutor is the other): an interactive shaping session in its own terminal, on the explicit harness, model, and effort its intake resolves.
It runs on Claude with Matt Pocock's skills, or on agy (Antigravity CLI) with Antigravity's built-in `/grill-me`.
`AGENTS.md` hard rule 4 and section 7 own the contract; `bin/fm-brief.sh --pilot` owns the brief the pilot reads; this skill owns the decisions around it.
A pilot reads the project, interviews the captain, and may research and prototype, but never changes the project, pushes, opens a PR, or dispatches work.
Everything durable goes into `data/<id>/`, and firstmate turns it into backlog items, glossary terms, and workers when the captain is done.

## When to launch one

Launch a pilot when the captain asks to grill, interview, shape, spec, or wayfind something and the answer is a conversation with them, not a deliverable you can produce alone.
The captain keeps talking to firstmate for everything else, so do not launch one for a question you can answer, an investigation a scout can finish, or a well-scoped feature a ship can build.
Intake resolves the project as for any task.
When the topic has no project behind it, host the pilot in the firstmate repository: its copy is only somewhere to stand.

## Choosing the approach

Choose at intake and say which you chose and why in one line; the captain can override it.

| Situation | Approach |
| --- | --- |
| The destination is clear and can be settled in one sitting, inside a project | `grill-with-docs` |
| The same, with no project | `grill-me` |
| A big or foggy effort, too large for one sitting, where the route itself is unclear | `wayfinder` |

Never wayfind a well-scoped feature: a map is for fog, and a feature whose route is clear is a grill and then tickets.
A grill escalates to wayfinder when it keeps needing research, prototypes, or another sitting; the pilot tells the captain when that happens, and firstmate then starts a wayfinder pilot from what the grill saved.
If the `mattpocock-skills` plugin is not installed on a Claude pilot, that is a blocker to report rather than a reason to improvise another interview.
An agy pilot supports only `grill-me`, with or without a project, and only on the tmux and Rex backends; `grill-with-docs` and `wayfinder` need Claude, so never substitute `grill-me` for them without the captain's agreement.

## Launching

1. File the backlog item first: `bin/fm-tasks-axi.sh add <id> "<title>" --kind pilot`.
2. Scaffold with `bin/fm-brief.sh <id> <repo> --pilot --approach <approach>`, adding `--harness agy` when the pilot will run on agy, and `--base-branch` only for a named branch.
   Fill `## Captain's intent` with the captain's own ask and the context needed to read it, and `## Firstmate spec` with only the build instructions the ask needs, as section 11 requires of any brief.
   For a later sitting, say in the intent which saved map it continues.
3. Resolve the pilot's profile through `AGENTS.md` section 4 intake like any worker's: when `config/crew-dispatch.json` exists, run `bin/fm-dispatch-resolve.sh` on the written brief, which tags it as a pilot session, and take the pilot rule's concrete harness, model, and effort from its `clear` answer or from the full intake on any other outcome.
   Without a dispatch file, choose an explicit model and effort under section 4's effort policy and the captain's recorded pilot preference, and never `max` without that explicit preference.
   The profile's harness must be the one the brief was scaffolded for: re-scaffold when intake resolves the other of claude and agy, and report a profile on any other harness as a configuration problem rather than launching elsewhere.
4. Load `harness-adapters`, then spawn with `bin/fm-spawn.sh <id> <project-dir> --pilot --harness <claude|agy> --model <model> --effort <effort>`, taking no delivery flags.
   With a dispatch file, spawn refuses a pilot that lacks any of the three before it makes a copy or a terminal, so a native default or a supervisor's own pin never stands in for the pilot's profile.
   Spawn waits for the initial brief turn and submits the approach as a typed slash command; if it reports an unconfirmed launch, inspect the terminal before retrying (`bin/fm-pilot-lib.sh` owns each harness's readiness and confirmation).
5. Tell the captain which terminal tab the pilot is in and that they can switch to it and start talking.
   A pilot, like any worker, takes a worktree place against `config/project-capacity`.

## While it runs

The pilot brief owns how it presents questions, including the interactive choice tool and its plain-text fallback.
A pilot waiting at its prompt for the captain is healthy, and the watcher and current-state reads treat it that way: do not steer it, read its chat, or act on its silence.
It appends a status line only for `done` (naming its artifact paths) or a genuine `blocked`; answer a blocker like any worker's.
A pilot whose agent has exited or crashed is still reported; recover it through `stuck-crewmate-recovery` and relaunch with `bin/fm-control.sh <id> relaunch --note "..."`, which resumes from its `data/<id>/` artifacts because the pilot's brief starts every launch by reading them.
When the captain changes or adds an ask mid-session, append their words to the brief's `## Captain's intent` as `AGENTS.md` section 7 says; they are already telling the pilot directly.
When shaping is settled, a Claude pilot asks the captain to type `/mattpocock-skills:to-spec`, then `/mattpocock-skills:to-tickets` in its terminal, using the brief's Firstmate record destinations; an unfinished wayfinder sitting keeps its map without requiring a spec.
An agy pilot writes the spec and tickets to those same destinations itself, with no further command from the captain.

## When it reports done

Read what the pilot wrote under `data/<id>/`, then give the captain the outcome in their terms: what was settled, what is proposed, and what stays open.

- `spec.md` and, for a wayfinder, `map.md`: the settled result.
  A spec is the substance a ship brief refers to, so carry it into those briefs rather than pointing at it.
- `decisions.md`: settled decisions with their reasons; keep it as the record behind the spec.
- `glossary.md`: route each term to the project's glossary home.
  A project with `data/glossary/<project>.md` keeps its terms and decision-record candidates privately there, added after inspecting the file; this is firstmate's own record to write.
  Any other project keeps them in the repository (`GLOSSARY.md`, `docs/adr/`), which only a ship may change, so dispatch one whose `## Firstmate spec` lists the terms and decisions to write.
- `tickets/<n>-<slug>.md`: file them in numeric order, which the pilot made dependency order, so each blocker exists before what it blocks: `bin/fm-tasks-axi.sh add <id> "<title>" --kind ship --repo <project> --body-file <ticket> --blocked-by <earlier-id>` (repeat `--blocked-by` for each edge, and omit it for a ticket blocked by `none`).
  Then dispatch the unblocked ones as ordinary workers through section 7 intake, resolving each ship's delivery mode and merge posture as always and carrying the ticket's what-to-build and acceptance criteria into its brief as substance.
  A map with no tickets files nothing until a later sitting produces some.

Questions that remain the captain's were inventoried by the pilot through `captain-hold-lifecycle`; relay them as the captain's calls.
Clean up with `bin/fm-teardown.sh <id>` once the artifacts are filed: it requires the pilot's map, spec, or decisions record and the completion gate, treats the worktree as scratch, and keeps `data/<id>/`.

## A later wayfinder sitting

A wayfinder spans sittings, and a restart must be a non-event: the saved `data/<id>/` map and its decisions are the state, never the old pilot's conversation.
Start the next sitting as a fresh pilot with a new task id, the same approach, and a copy of the saved artifacts: scaffold its brief, then copy `map.md`, `spec.md`, `decisions.md`, `glossary.md`, and `tickets/` from the earlier `data/<id>/` into `data/<new-id>/` before spawning.
The new pilot reads them first, tells the captain where the map stands, and carries on from its frontier.
Tear the earlier pilot down only after its own artifacts and completion gate are in order, and file glossary terms and tickets from whichever sitting settled them, never twice.
