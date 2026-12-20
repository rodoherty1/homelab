Run Nextcloud with Postgres and Redis. Bind-mount all persistent data from paths set in `.env`; never use anonymous volumes.

Set memory limits on every container. Do not expose Nextcloud publicly; keep trusted domains and URLs as placeholders in committed files.
