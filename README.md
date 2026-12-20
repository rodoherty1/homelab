# homelab

A self-hosted homelab for family photos, documents and media.

- **Photos**: Immich
- **Documents**: Nextcloud
- **Music and movies**: Jellyfin

Everything runs as Docker containers on a Proxmox host, is reachable remotely only over a private VPN, and is backed up following the 3-2-1 rule.

## Repository layout

- `immich/`, `nextcloud/`, `jellyfin/`: one folder per app
- `scripts/`: provisioning and backup scripts
- `docs/`: runbooks
