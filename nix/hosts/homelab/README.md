# homelab

Raspberry Pi 4 server. Services are enabled in `configuration.nix`; their
modules live in `../../common/services/`. Run everything from this directory
through `make` (`make help` lists the targets).

## Setup

- **Where it builds:** `make deploy` and `make boot` build on the Pi.
  `make deploy-local` and `make boot-local` build on this machine instead, which
  on x86_64 needs `boot.binfmt.emulatedSystems = [ "aarch64-linux" ];` (tower
  already has it).
- **Connection:** add a `Host homelab` entry to `~/.ssh/config`, or fill in
  `HOST_IP` / `DEPLOY_USER` / `DEPLOY_PORT` / `SSH_KEY` in `.env`.
- **Secrets** (both git-ignored):
  - `cp .env.example .env` and fill it in.
  - Save a Proton VPN WireGuard config as `proton.conf` in this directory.
    qBittorrent stays down without it.

## First install

Flash the NixOS aarch64 SD image (it has the `FIRMWARE` and `NIXOS_SD`
partitions that `configuration.nix` mounts), boot it, and make sure you can
SSH in with sudo. Then switch it to this flake in place:

```sh
make deploy
make secrets
```

Remote reinstalls (nixos-anywhere) don't work on the Pi 4. They need kexec, and
the Pi's spin-table firmware can't take CPUs offline for it.

Then, once:

- `make ssh`, then `sudo tailscale up`. In the Tailscale admin console:
  - Approve the homelab's `192.168.0.101/32` subnet route.
  - Under DNS, add `192.168.0.101` as a split DNS nameserver for `musey.casa`.

  After that, `*.musey.casa` resolves and loads from any tailnet device, even
  away from home. Linux clients also need `sudo tailscale set --accept-routes`.
- HTTPS uses a Let's Encrypt wildcard for `*.musey.casa`, issued over DNS-01
  through the Namecheap API. Fill in `NAMECHEAP_API_*` in `.env` and whitelist
  the home's public IPv4 in Namecheap before deploying. If the public IP
  changes, renewals fail until the whitelist is updated. Check with
  `journalctl -u acme-order-renew-musey.casa`.
- Give the backup drive the ext4 label `backup` so it mounts at `/mnt/backup`.
- Every service gets an admin account from `ADMIN_USERNAME` and
  `ADMIN_PASSWORD` in `.env`, and the arr stack is wired together: Prowlarr
  syncs to Sonarr, Radarr and Lidarr, which all use qBittorrent, Bazarr and
  Seerr talk to Sonarr and Radarr, and Seerr signs in through Jellyfin.
  Autopulse refreshes Jellyfin when Sonarr or Radarr change files. Maintainerr is
  connected to Jellyfin, Sonarr, Radarr and Seerr but deletes nothing until you
  add rules; it has no login, so Caddy asks for the admin credentials. API keys
  are generated on the server in `/var/lib/app-secrets`. Each service has a
  `<name>-setup` unit that runs after it starts; check one with
  `journalctl -u sonarr-setup`. Links are on `https://musey.casa/admin/`.
- Changing the admin password in `.env` and running `make secrets` updates it
  in the arrs, Autopulse, Maintainerr, qBittorrent, Bazarr, AdGuard, Forgejo, Paperless, Readeck,
  Calibre-Web, Syncthing and kosync. Jellyfin, Seerr, Immich, Navidrome,
  Audiobookshelf, Home Assistant, Music Assistant and Miniflux only use it to
  create the first account, so change it in their UIs too. Aurral and
  DroppedNeedle are not set up automatically: create their admin account and
  connect Lidarr, Navidrome and download clients in their UIs. Both write into
  the shared music folder.

## Updating

| Change | Command |
|---|---|
| Any `.nix` file | `make deploy` (or `make deploy-local`) |
| Apply on next reboot instead of now | `make boot` (or `make boot-local`) |
| Try a change without making it the boot default | `make test` |
| `.env` or `proton.conf` | `make secrets` |
| Undo the last deploy | `make rollback` |
| Check that it builds, no deploy | `make build` |
| Pull newer packages | `nix flake update`, then `make deploy` |
| Copy the source to the Pi without building | `make push` |
| See which services are running | `make service-list` |

`services.nix` lists the units that `make service-list` reports on and that
`restart.nix` keeps restarting. Add a service there when you enable one.

### Source on the Pi

`deploy`, `test` and `boot` copy the whole `nix/` directory to
`~/src/<YYYY-MM-DD-HH-MM-SS>` on the Pi, then build it there and activate it.
`.env`, `proton.conf` and `result` links aren't copied. The `-local` variants
copy the source too, but build on this machine.

So the newest `~/src/` directory on the Pi is always the source it's running.
To pick up from another machine, fetch it:

```sh
scp -r "homelab:src/$(ssh homelab 'ls ~/src | tail -n1')" ./nix
```

Or rebuild on the Pi from a copy:

```sh
sudo nixos-rebuild switch --flake "path:$HOME/src/<timestamp>?dir=hosts/homelab#homelab"
```

Old copies aren't deleted. Each is under 1MB, so clear out `~/src` now and then.
