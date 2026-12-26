# Deploy Jellyfin

Run on the Docker VM. The repository is cloned at `/opt/homelab`.

## Deploy (manual)

1. `cd /opt/homelab && git pull`, then `cd jellyfin`.
2. Create the config and cache folders owned by your user: `sudo install -d -o "$(id -u)" -g "$(id -g)" /srv/data/appdata/jellyfin/config /srv/data/appdata/jellyfin/cache`.
3. `cp .env.example .env`, then edit `.env`: set `TZ`, and make `JELLYFIN_UID` and `JELLYFIN_GID` match the output of `id -u` and `id -g`. Remove the `<` and `>` placeholders.
4. `docker compose up -d`.

## Verify

- `docker compose ps`: the container is `running` (and `healthy` after a minute).
- `curl -si http://localhost:8096/health | head -n 10` shows `200` and `Healthy`.
- `docker stats --no-stream`: memory is under the limit.
- Open `http://<VM_IP>:8096` from another device and complete the setup wizard.

## Configure in the web UI (manual)

- Create the admin account (store the password in your password manager).
- Add two libraries: **Movies** pointing at `/media/movies`, and **Music** pointing at `/media/music`.
- Dashboard > Playback: leave hardware acceleration set to **None**.
- Optional: in each user's profile, turn off "Allow video playback that requires transcoding" so clients direct play and the CPU stays free.

## Test playback

- Copy one H.264 file into `/srv/data/movies`, run a library scan, and play it from a browser.
- During playback, the playback info (the "i" icon) should say **Direct Play**.
- **Direct Stream** with the reason "audio codec is not supported" (for example AC3 in a browser) is fine: only the audio is converted. Leave transcoding allowed, or such films will not play in browsers.
- Keep films H.264. Other codecs (for example HEVC) make Jellyfin re-encode the video in software for many clients, which maxes the CPU. See `tv-client.md`.
- New files can take a while to appear; run **Scan Library** to see them immediately. The library folder to add is `/media/movies`; `/config/root/default/...` is Jellyfin's internal settings folder.
- Media is mounted read-only. Add and delete films on the VM in `/srv/data/movies` (then rescan); deleting from the Jellyfin UI and saving subtitles or metadata next to films are denied by design.
