Do not enable hardware transcoding by default. Assume clients direct play H.264 1080p. Do not add device mappings or `group_add` unless a transcoding need is confirmed.

Keep Jellyfin's config and database on local SSD-backed storage. Media paths come from `.env` and are mounted read-only; media is replaceable and is not backed up. The container runs as the VM user (`JELLYFIN_UID`/`JELLYFIN_GID`), so the config and cache folders must be owned by that user. Set a memory limit. Do not expose Jellyfin publicly.

Pin `JELLYFIN_VERSION`. To upgrade: back up the config folder, read the release notes, change the pinned version, then run `docker compose pull && docker compose up -d`.
