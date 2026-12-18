#!/usr/bin/env bash
# Usage: fm-dispatch-quota.sh [--json] [provider ...]
# Read quota evidence for dispatch. Without single-account pins, pass through
# the ordinary all-provider snapshot. With pins, supply each distinct provider
# needed by the candidates and their floors. Read each provider once; a pinned
# Claude or Codex read uses only that profile's credential file. TOON prints
# one report per provider; --json joins provider rows for fm-quota-choose and
# the typed resolver, retaining account keys from multi-account responses.
set -u -o pipefail
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CONFIG=${FM_CONFIG_OVERRIDE:-${FM_HOME:-${FM_ROOT_OVERRIDE:-${SCRIPT_DIR%/bin}}}/config}
# shellcheck source=bin/fm-worker-account-lib.sh
. "$SCRIPT_DIR/fm-worker-account-lib.sh"
# shellcheck source=bin/fm-quota-axi-lib.sh
. "$SCRIPT_DIR/fm-quota-axi-lib.sh"

case "${1:-}" in
  -h|--help) sed -n '2,/^set /{ /^#/s/^# //p; }' "$0"; exit 0 ;;
  --json) format=json; shift ;;
  *) format=toon ;;
esac

command -v quota-axi >/dev/null 2>&1 || { echo 'error: quota-axi not installed' >&2; exit 1; }
claude_pin=$(fm_worker_account_resolve claude "$CONFIG" config/claude-account) || exit 2
codex_pin=$(fm_worker_account_resolve codex "$CONFIG" config/codex-account) || exit 2
for runner in claude codex; do
  pin_var=${runner}_pin
  if [ -n "${!pin_var}" ] && { [ -e "$CONFIG/$runner-accounts" ] || [ -L "$CONFIG/$runner-accounts" ]; }; then
    echo "error: config/$runner-accounts and config/$runner-account are both present" >&2
    exit 2
  fi
done
if [ -z "$claude_pin$codex_pin" ]; then
  [ "$format" != json ] || exec quota-axi --json
  exec quota-axi
fi
[ "$#" -gt 0 ] || { echo 'error: supply the dispatch providers to measure under the worker account pins' >&2; exit 2; }

for provider in "$@"; do
  [[ "$provider" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || { echo 'error: expected a single provider ID per argument' >&2; exit 2; }
done

read_provider() {
  local provider=$1 pin='' root var=''
  shift
  case "$provider" in
    claude) pin=$claude_pin; var=CLAUDE_CONFIG_DIR ;;
    codex) pin=$codex_pin; var=CODEX_HOME ;;
  esac
  if [ -z "$pin" ]; then
    quota-axi --provider "$provider" "$@"
  else
    root=${pin%%$'\t'*}
    [ "$root" != ordinary ] || root="${HOME:?}/.$provider"
    fm_quota_root_read_prefix "$provider" "$var" "$root"
    env "${FM_QUOTA_READ_ENV[@]}" quota-axi --provider "$provider" ${FM_QUOTA_READ_MODE[@]+"${FM_QUOTA_READ_MODE[@]}"} "$@"
  fi
}

read_providers() {
  local provider snapshot rc=0
  for provider in "$@"; do
    if [ "$format" = toon ]; then
      read_provider "$provider" || rc=1
    else
      # Unmeasurable subscriptions can exit nonzero with a valid unknown row.
      if ! snapshot=$(read_provider "$provider" --json); then
        [ -n "$snapshot" ] || continue
      fi
      if ! fm_quota_json_valid <<< "$snapshot" ||
        ! jq -ce --arg p "$provider" 'select(all(.providers[]; .provider == $p))' <<< "$snapshot"; then
        echo "error: invalid quota snapshot for $provider" >&2
        return 1
      fi
    fi
  done
  return "$rc"
}

if [ "$format" = toon ]; then
  read_providers "$@"
else
  snapshots=$(read_providers "$@") || exit 1
  jq -s '
    (any(.[]; .schemaVersion == 6)) as $multi |
    {schemaVersion: (if $multi then 6 else 5 end),
     providers: [.[] | .schemaVersion as $schema | .providers[] |
       if $multi and $schema == 5 then . + {accountKey: "default"} else . end]}' <<< "$snapshots"
fi
