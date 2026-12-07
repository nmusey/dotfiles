# Music services

Aurral and DroppedNeedle are both enabled while they are compared. Keep one and
set the other's `enable` to `false` in `configuration.nix`.

| Service | URL | Module |
|---|---|---|
| Aurral | https://aurral.musey.casa | `common/services/aurral.nix` |
| DroppedNeedle | https://droppedneedle.musey.casa | `common/services/droppedneedle.nix` |

Both run as Podman containers under UID 1000, with `/srv/media` mounted at
`/data`, and use `/data/music`, the same folder as Lidarr and Navidrome.
Neither has a `-setup` unit, so everything below is done in the web UI.
Check that they are running with `make service-list`, and read logs with
`journalctl -u podman-aurral` or `journalctl -u podman-droppedneedle`.

## Aurral

State is in `/var/lib/aurral`.

1. Open the URL and create the local admin account.
2. Settings > Library: check the library folder is `/data/music`.
3. Playlist imports: choose Spotify, then Connect Spotify. Sign-in goes
   through the shared Lidarr Spotify app, so no developer app or Premium
   should be needed. It must be renewed every six months.
4. Import **Liked Songs**, which is first in the list, and other playlists,
   each with a sync schedule.
5. Optional: Settings > Plugins > Lidarr, enter `http://127.0.0.1:8686` and the
   Lidarr API key from `/var/lib/app-secrets/lidarr-api-key`, then Test.
   Lidarr needs the Aurral plugin, version 0.3.0 or later, to receive only the
   albums you request.

Docs: https://docs.aurral.org

## DroppedNeedle

Formerly MusicSeerr. Version 3 does not use Lidarr for downloads. State is in
`/var/lib/droppedneedle`. Its database is in `data/`, which restic backs up.

1. Open the URL and create the first admin account. The setup guide opens.
2. Settings > Library: add `/data/music`, then Scan for changes.
3. Settings > Indexers / Prowlarr: `http://127.0.0.1:9696` and the key from
   `/var/lib/app-secrets/prowlarr-api-key`.
4. Settings > Download Client: slskd, SABnzbd, NZBGet or Deemix. qBittorrent
   needs a community plugin, so nothing works out of the box with the
   torrent setup here.
5. Settings > Navidrome or Jellyfin, for playback through those servers.
6. Optional: Settings > Lidarr Import copies the artists Lidarr monitors into
   follows, using the Lidarr address and key from Aurral step 5.

Spotify sync needs your own Spotify developer app, whose owner must have
Premium. Without it, import a Spotify library export as CSV with
[needlectl](https://github.com/mimnix/needlectl), which uses the API at
`/api/v3`.

Docs: https://github.com/DroppedNeedle/DroppedNeedle/tree/main/docs
