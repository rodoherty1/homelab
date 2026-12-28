# Deploy Nextcloud

Run on the Docker VM. The repository is cloned at `/opt/homelab`.

## Deploy (manual)

1. `cd /opt/homelab && git pull`, then `cd nextcloud`.
2. Create the folders Nextcloud writes to, owned by the container's web user: `sudo install -d -o 33 -g 33 /srv/data/docs/nextcloud /srv/data/appdata/nextcloud/html`.
3. `cp .env.example .env`, then edit `.env`: set the trusted addresses (space-separated, for example the VM address), the admin username and password, and a new database password (letters and digits only). Store the passwords in your password manager. Remove the `<` and `>` placeholders.
4. `docker compose up -d`. The first start installs Nextcloud and takes a minute or two.

## Verify

- `docker compose ps`: `db` is healthy and `app`, `cron` and `redis` are running.
- `curl -si http://localhost:8080/status.php | head -n 20` shows `HTTP/1.1 200 OK` and a body with `"installed":true`. Right after the first start Nextcloud is still installing and the body can be empty or an error, so wait a minute and repeat. A `400` means the address is not in the trusted domains.
- Open `http://<VM_IP>:8080` from another device and log in with the admin account.
- `docker stats --no-stream`: each container is under its memory limit.
- In Administration settings > Basic settings, set Background jobs to **Cron**. After several minutes the "last job ran" time updates.
- Administration settings > Overview lists any warnings; note them and tell the agent.

## Then

- Create an account for each family member.
- Keep the admin account for administration only: create a second admin, remove the daily-use account from the admin group, and give normal accounts a storage quota that leaves room for the other apps on the shared disk.
- Test file upload from a browser, then later from the phone app.
