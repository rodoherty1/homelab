Commit the upstream `docker-compose.yml` unmodified. Put local changes (memory limits, paths) in `compose.override.yaml`. Pin `IMMICH_VERSION` in `.env.example`.

To upgrade: back up the database, read the release notes for breaking changes, bump the pinned version (replacing the upstream compose file if the release changed it), then run `docker compose pull && docker compose up -d`. Upgrade mobile apps before the server.

Keep the Postgres data directory on local SSD-backed storage, never a network share. Keep machine learning job concurrency low and set a memory limit on the machine learning container.
