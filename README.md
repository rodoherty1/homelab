# homelab

Setup scripts and configuration for a self-hosted homelab: photos (Immich), documents (Nextcloud) and media (Jellyfin) on a Proxmox host.

## Design

- Proxmox host running one Docker VM.
- Apps run as Docker Compose stacks with bind mounts and memory limits.
- The VM is rebuildable. Persistent data lives on a separate data disk.
- Remote access over a private VPN only. Nothing is exposed publicly.
- 3-2-1 backups with encrypted copies, database dumps and tested restores.

## Layout

```
immich/       upstream docker-compose.yml, compose.override.yaml, .env.example
nextcloud/    compose.yaml, .env.example
jellyfin/     compose.yaml, .env.example
scripts/      VM provisioning and backup scripts
docs/         runbooks (rebuild, restore)
```

## Secrets

Never commit secrets or environment-specific values. Real `.env` files are git-ignored. Commit `.env.example` templates with placeholders only.

## Upgrading Immich

1. Back up the database.
2. Read the release notes for breaking changes.
3. Update the pinned `IMMICH_VERSION`, replacing the upstream compose file if the release changed it.
4. Upgrade the mobile apps first, then run `docker compose pull && docker compose up -d`.
