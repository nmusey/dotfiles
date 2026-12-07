#!/usr/bin/env bash
# Prints the state of every service listed in services.nix, as the Pi's
# systemd sees it right now.
#
# Run via `make service-list`, which passes the target and any SSH options
# (SSH_OPTS) from the Makefile's connection settings.
#
# Usage: scripts/service-list.sh <ssh-target>

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="${1:-}"

if [ -z "$TARGET" ]; then
  echo "Usage: $0 <ssh-target>" >&2
  exit 1
fi

units=$(nix-instantiate --eval --strict "$REPO_ROOT/services.nix" | tr -d '[]"')

# shellcheck disable=SC2086
ssh ${SSH_OPTS:-} "$TARGET" bash -s -- $units <<'EOF'
for unit in "$@"; do
  active= sub= job= result=
  while IFS='=' read -r key value; do
    case $key in
      ActiveState) active=$value ;;
      SubState) sub=$value ;;
      Job) job=$value ;;
      Result) result=$value ;;
    esac
  done < <(systemctl show -p ActiveState -p SubState -p Job -p Result "$unit.service")

  case $active in
    active)     state=$([ "$sub" = running ] && echo running || echo "active ($sub)") ;;
    activating) state="starting ($sub)" ;;
    failed)     state="failed ($result)" ;;
    *)          state=$([ -n "$job" ] && echo "waiting (start queued)" || echo stopped) ;;
  esac
  printf '%-22s - %s\n' "$unit" "$state"
done
EOF
