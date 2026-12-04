#!/usr/bin/env bash
# Temporary: wipes all service state and media on the Pi, then reboots so
# every service starts fresh. Keeps /etc/homelab, Tailscale, ACME certs,
# Syncthing, Calibre-Web and /srv/Documents.
#
# Stopping services one by one hits ordering problems, so the wipe runs as a
# transient unit that isolates rescue.target (stopping everything, sshd
# included), deletes the data, and always reboots afterwards.
#
# Run via `make reset`, which passes the target and SSH_OPTS.
#
# Usage: scripts/reset-data.sh <ssh-target>

set -euo pipefail

TARGET="${1:-}"

if [ -z "$TARGET" ]; then
  echo "Usage: $0 <ssh-target>" >&2
  exit 1
fi

echo "This deletes all service data in /var/lib and everything in /srv/media on $TARGET."
echo "Kept: /etc/homelab, Tailscale, ACME certs, Syncthing, Calibre-Web, /srv/Documents."
read -r -p "Type 'reset' to continue: " answer
[ "$answer" = reset ] || { echo "Aborted."; exit 1; }

echo ">> Uploading reset script to $TARGET:/run/homelab-reset.sh"
ssh ${SSH_OPTS:-} "$TARGET" 'sudo install -m 700 /dev/stdin /run/homelab-reset.sh' <<'REMOTE'
#!/run/current-system/sw/bin/bash
set -uo pipefail
export PATH=/run/current-system/sw/bin:$PATH
trap 'echo ">> rebooting"; sync; systemctl reboot' EXIT

sleep 3
echo ">> isolating rescue.target"
systemctl isolate rescue.target

KEEP='/var/lib/(nixos|systemd|tailscale|acme|private|containers|cni|dhcpcd|NetworkManager|bluetooth|AccountsService|lastlog|logrotate\.status|misc|machines|portables|upower|lightdm|lightdm-data|syncthing|calibre-web)'
echo ">> deleting service state"
find /var/lib -mindepth 1 -maxdepth 1 -regextype egrep ! -regex "$KEEP" -print -exec rm -rf {} +
find /var/lib/private -mindepth 1 -maxdepth 1 -print -exec rm -rf {} +
rm -rf /var/backup/postgresql

echo ">> deleting media and downloads"
find /srv/media -mindepth 2 -delete

echo ">> done"
REMOTE

echo ">> Starting reset; the SSH connection will drop"
ssh ${SSH_OPTS:-} "$TARGET" 'sudo systemd-run --unit=homelab-reset --collect -p IgnoreOnIsolate=yes /run/homelab-reset.sh'

echo ">> Waiting for $TARGET to come back"
sleep 30
for _ in $(seq 1 60); do
  if ssh ${SSH_OPTS:-} -o ConnectTimeout=5 -o BatchMode=yes "$TARGET" true 2>/dev/null; then
    echo ">> Reset log:"
    ssh ${SSH_OPTS:-} "$TARGET" 'sudo journalctl -b -1 -u homelab-reset --no-pager -o cat'
    echo ">> Setup units are running; follow them with: ssh $TARGET journalctl -f -u '*-setup'"
    exit 0
  fi
  sleep 10
done

echo "$TARGET didn't come back within 10 minutes; check it on the console." >&2
exit 1
