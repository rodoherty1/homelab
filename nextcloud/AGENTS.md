Run Nextcloud with Postgres, Redis and a separate cron container, using the pinned apache image. Bind-mount all persistent data from paths set in `.env`; never use anonymous volumes. Set memory limits on every container (variables in `.env.example`).

The Nextcloud app and data folders must be owned by uid 33 (`www-data` in the image) before first start. Keep trusted domains and the admin account as placeholders in committed files.

Do not expose Nextcloud publicly. To upgrade: back up the database, read the release notes, change the pinned version one major version at a time (never skip a major), then run `docker compose pull && docker compose up -d`.
