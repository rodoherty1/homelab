# Deploy Immich

Run on the Docker VM. The repository is cloned at `/opt/homelab`.

## Deploy (manual)

1. `cd /opt/homelab && git pull`, then `cd immich`.
2. `cp .env.example .env`, then edit `.env`: set `TZ` and a new `DB_PASSWORD` (letters and digits only; store it in your password manager). Remove the `<` and `>` placeholders.
3. `docker compose up -d`. The first start downloads the images and can take a few minutes.

## Verify

- `docker compose ps`: all four containers are `running` and show `healthy` after a minute or two.
- `curl -s http://localhost:2283/api/server/ping` returns a `pong` response.
- `docker stats --no-stream`: each container's memory is below its limit.
- Open `http://<VM_IP>:2283` from another device, create the admin account, and upload one photo. Confirm the file appears under the upload location on the data disk.

## Configure in the admin UI (manual)

- **Administration > Settings > Job Settings**: set the concurrency of smart search, face detection and facial recognition to 1.
- **Administration > Settings > Machine Learning**: choose a smaller smart-search model if memory is tight.

## Watch the first import

Memory is tightest during the first large import. Run `docker stats` and check that nothing is repeatedly restarted (`docker compose ps`). If a container is killed for memory, lower the job concurrency or raise its limit in `.env`, then `docker compose up -d`.
