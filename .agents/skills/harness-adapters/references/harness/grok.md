# Grok Build

Verified the unified Grok Build 2.0.21 worker on tmux with Gemini 4 Neon through Cursor on 2026-12-15.
The [composer matrix](../../../../../docs/verification/runtime-backends.md#composer-classification-matrix) records the live guard and earlier title variants.
The spawn passes the encoded brief as a positional prompt with `--always-approve`.

## Operating facts

| Fact | Value |
|---|---|
| Busy state | Mid-turn `Ctrl+c:cancel` is absent from the idle bar `Shift+Tab:mode │ Ctrl+x:shortcuts` and the startup queue. |
| Exit | `/exit` prints `Resume this session with: grok --resume <session-id>`; fallback is `Ctrl+Q` twice within 1000ms, `Ctrl+D` quits in VS Code-family terminals, and `Ctrl+C` interrupts. |
| Interrupt | After a single `Ctrl+C`, check for `Turn cancelled by user` or a restored draft. |
| Skill | `/<skill>`, for example `/no-mistakes`, with end-to-end user-skill discovery, invocation, and real `no-mistakes axi run` evidence; the popup may consume Enter and fill an argument placeholder, requiring a real second Enter. |
| Autonomy | `--always-approve`, footer `· always-approve`, verified unattended; `--permission-mode bypassPermissions` is stronger equivalent. |
| Marker | `GROK_AGENT=1` on child or tool processes in 0.2.73 and no `CLAUDECODE`; a 1.0.0 hook instead had `GROK_HOOK_EVENT`, `GROK_HOOK_NAME`, `GROK_SESSION_ID`, and `GROK_WORKSPACE_ROOT` without `GROK_AGENT`, so ancestry guarantees identity. |
| Resume | `grok --resume <session-id>`, or `grok -c` / `--continue` for cwd latest; `--fork-session` creates a new id. |
| Model | Check `grok models` for `gemini-4-neon` on a Cursor login before selecting it with `--model`. |
| Effort | Neon accepted `--reasoning-effort` at low, medium and high (fallback in `references/common/model-and-effort.md`). |

Reliable Grok rules must account for hook markers as well as the child fast path.
`../../../docs/turnend-guard.md` under "Harness integrations" owns the marker contract.

## Submission and startup

Slash autocomplete can turn the first Enter into selection plus an argument hint, including `/no-mistakes`'s optional task argument or `/compact compaction instructions`, without submission.
The shared classifier keeps that text pending, and retry sends the second Enter on both verified backends; Herdr may also prove a turn through native state.

On 2026-07-03 two Grok 0.2.82 Herdr workers left `/no-mistakes` typed for minutes while send returned success.
Old Herdr logic treated any pane delta as submission, including popup closure and placeholder fill.
Tmux and Herdr now route captures through `../../../bin/fm-composer-lib.sh`, which classifies real text on every proven content row.
`../../../docs/herdr-backend.md` owns the boundary and `../../../tests/fm-backend-herdr.test.sh` covers it.

Wait for the queued brief to start and the model title to settle, since the startup bar can show `Ctrl+;:queue` and a previous effort.
For time-critical steering, verify the inbox record moved into `handled/`.
A successful send can leave text pending, including an unsent notification restored on interrupt.
Check the entire draft before using the Enter key path to resubmit it.

The "Run Grok Build in a project directory?" picker appears only outside a project, such as home, Desktop, Downloads, or `/tmp`.
The spawn starts in the isolated git root, so that picker stays absent and needs no key.
For unavoidable non-project launch, `[hints] project_picker_disabled = true` in `~/.grok/config.toml` suppresses the picker.
The project picker and the folder-trust gate are separate dialogs.
Unified 2.0.21 asked "Do you trust the contents of this directory?" at a fresh git root.
In a linked worktree 1.0.41 displayed the primary checkout path.
Verify the actual pane working directory against task metadata and check the scope of the trust grant before answering.
Answer the gate with the key path's Enter (`../../../bin/fm-send.sh <target> --key Enter`).
`../../../bin/fm-send.sh` carries only Escape, Enter, and C-c, and a literal `y` has no sanctioned route.
Enter selects "Yes, proceed" and persists trust in `${GROK_HOME:-$HOME/.grok}/trusted_folders.toml`.
Trust can enable project hooks for later sessions across the primary checkout.
Confirm the worker processes the queued brief.

## Training opt-in

Leave "Help improve Grok" off if offered.
On the Cursor login 2.0.21 showed no opt-in and `/privacy` displayed `Account managed` for coding data, retention and training.
Verify the effective policy in the Cursor account before sending sensitive work.

## MCP access

Run `grok inspect --json` in the worker root and inspect only the server names and sources.
Use `grok mcp doctor --json` for discovery diagnostics and `/mcps` in the worker for actual session readiness.
Unified 2.0.21 reads user and project Grok `config.toml`, Claude configuration, user and project Cursor `mcp.json`, and project `.mcp.json`.
The bundled MCP guide gives that precedence for duplicate names.
Claude entries won over identically named Cursor servers in the live check, so `grok mcp list` alone missed active definitions.

Check hosted Cursor connectors separately from local entries.
Linear and Notion calls succeeded even when their local Cursor entries were unavailable.
Grafana, ClickHouse, Metabase, Amplitude and Sentry required sign-in in the clean Grok home.
Have the operator authenticate missing servers in `/mcps` and verify a read-only call in a fresh worker before routing dependent work.
The daemon keeps separate session sign-ins that doctor cannot see.
Do not assume Cursor's `mcp-auth.json` transfers to Grok or link credential stores.

## Composer

The unified worker embeds `Gemini 4 Neon (medium) · always-approve` in an aligned rounded bottom border.
The shared classifier also accepts the observed low and high titles.

Fresh placeholder `Type a message...` uses dark 24-bit TRUECOLOR, not SGR-2.
`fm_composer_strip_ghost` in `../../../bin/fm-composer-lib.sh` drops dim or faint and truecolor below `FM_COMPOSER_GHOST_LUMA_MAX`, default 128.
On Grok 0.2.93, real input `38;2;224;222;244` measured about 225 luminance, while borders and placeholder ranged from `38;2;50;47;70` through `38;2;110;106;134`, about 51-110, and were dropped.
The truecolor rule assumes the fleet's dark theme; SGR-2 is theme-independent.
Coverage is `../../../tests/fm-composer-ghost.test.sh` and `../../../tests/fm-backend-herdr.test.sh`.

Tmux `#{cursor_y}` may point at the pristine composer's bottom border.
The shared classifier locates the full box and all content rows, so border cursor and multi-row composers require no adapter offsets.

## Worker turn-end hook

Grok fires `Stop` each turn.
Project hooks require folder trust in `~/.grok/trusted_folders.toml`, which the spawn does not edit, though answering the folder-trust gate above writes it; global `~/.grok/hooks/` is always trusted.
The spawn installs guarded global `fm-turn-end.json` and `fm-turn-end.sh`.
They act only when workspace `.fm-grok-turnend` matches the registry under `~/.grok/hooks/fm-turn-end.d/`, then touch the task's `state/<id>.turn-ended` through always-set `GROK_WORKSPACE_ROOT`, which equals the worktree.
This stays outside the worktree, needs no trust grant, and writes only Firstmate files.
`../../../bin/fm-teardown.sh` removes the gitignored pointer before pooling.
Secondmates skip it because idle is healthy and ordinary stale-pane detection does not apply.

## Primary integration

Verified on 2026-07-28 with 0.2.112 and genuine pre-native 0.2.73.
`.grok/hooks/fm-primary-turnend-guard.json` invokes `../../../bin/fm-turnend-guard-grok.sh`.
The exact running Stop payload selects same-process continuation on 0.2.112; 0.2.73 omits that capability and needs one guarded `grok --resume`.
`../../../docs/turnend-guard.md` owns adaptive and malformed-input behavior.

Grok also loads Claude project settings, so Claude entries for Grok-covered events stand down under `GROK_AGENT` or `GROK_HOOK_EVENT`; that owner records the exact set and why `GROK_SESSION_ID` is excluded.
Project-local hooks require launch-time `--trust`; without it the guard steps aside and `../../../bin/fm-guard.sh` is the next-command alarm.
Watcher supervision remains tracked background notification around `../../../bin/fm-watch-arm.sh`, not Pi-style extension ownership.
In a home with `config/supervision-host` and no `config/supervision-host-off` the session-start block renders that background call as `../../../bin/fm-supervision-host.sh park`, with Claude's print mode as its headless engine; [`supervision-host.md`](../../../../../docs/supervision-host.md) owns the host.
PreToolUse blocks directly, but every `$VAR` in a hook command needs inline `:-default` or Grok refuses the hook.
