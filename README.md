# homelab

Setup scripts and configuration for my homelab: Immich (photos), Nextcloud (documents) and Jellyfin (music and movies) on a Proxmox host, reachable remotely over Tailscale.

## Hardware

- Lenovo ThinkCentre M720q Tiny: i5-8500T, 16GB RAM, 1TB SSD.
- 500GB USB drive for backups.

## Design

- Proxmox on ext4 with LVM-thin. No ZFS.
- One Docker VM (CPU type `host`) with a small disposable OS disk and a separate data disk.
- Apps run as Docker Compose stacks with bind mounts and memory limits.
- No Jellyfin hardware transcoding at first. Use H.264 1080p files so clients direct play.
- Remote access via Tailscale only. Never expose services directly.

## Layout

```
immich/       upstream docker-compose.yml, compose.override.yaml, .env.example
nextcloud/    compose.yaml, .env.example
jellyfin/     compose.yaml, .env.example
scripts/      VM provisioning and restic backup scripts, systemd units
docs/         runbooks (rebuild, restore)
```

## Data paths

All persistent data lives on the data disk under `/srv/data/{photos,docs,music,movies}`. Backup scripts and compose files depend on this layout.

## Backups (3-2-1)

- Copy 1: live data on the SSD.
- Copy 2: restic to the USB drive.
- Copy 3: restic to S3 with lifecycle rules.
- Databases are dumped before each run. Test restores are required.

## Secrets

Never commit secrets. Real `.env` files are git-ignored. Commit `.env.example` templates only. The restic password and S3 keys live in a password manager.

## Upgrading Immich

1. Back up the database.
2. Read the release notes for breaking changes.
3. Update the pinned `IMMICH_VERSION`, replacing the upstream compose file if the release changed it.
4. Upgrade the phone apps first, then run `docker compose pull && docker compose up -d`.
