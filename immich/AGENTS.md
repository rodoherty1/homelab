Commit the upstream `docker-compose.yml` unmodified, taken from the release matching the pinned `IMMICH_VERSION` (`https://github.com/immich-app/immich/releases/download/<VERSION>/docker-compose.yml`). Put local changes in `compose.override.yaml`; never edit the upstream file.

Settings come from `.env` (created from `.env.example`; never committed). Data lives under the VM data path. Keep the Postgres data directory on local SSD-backed storage, never a network share. Container memory limits and machine learning tuning are variables in `.env.example`.

Job concurrency and the smart-search model are set in the Immich admin UI, not in files.

To upgrade: back up the database, read the release notes for breaking changes, download the new release's compose file and diff it against the committed one, bump the pinned version, then run `docker compose pull && docker compose up -d`. Upgrade mobile apps before the server.
