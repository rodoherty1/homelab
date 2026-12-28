# Migrate existing data

Moves photos from Google Photos (a fresh export) and any old archives into Immich with `immich-go`. Music is restored separately for Jellyfin.

Do not delete anything at the source (Google, old drives, cloud copies) until the data is verified in the homelab and backed up.

## Source priorities

- **Google Photos**: request a fresh, complete export. It is the authoritative copy and needs no old drive.
- **Old drive**: if it reports read errors (`dmesg` shows `medium error` or `I/O error`), treat it as failing. Read as little as possible. Rescue only files that exist nowhere else, with `ddrescue`, then detach and retire the drive. Do not use it as a backup target.
- **Older archives in cloud storage**: download and import them the same way.
- **Music**: restore from the cloud copy once the photos are verified.

## 1. Rescue a unique archive from a failing drive (manual)

Skip this step if the old drive is healthy or the content exists elsewhere.

1. On the Proxmox host, find the drive's USB ID by comparing `lsusb` before and after plugging it in (allow a spinning disk time to spin up). Attach it to the VM: `sudo qm set <VM_ID> --usb0 host=<VENDOR_ID>:<PRODUCT_ID>`. The VM must run a kernel with USB support (the standard Debian kernel, not the cloud kernel).
2. In the VM, identify the disk by size and model with `lsblk -o NAME,SIZE,MODEL,SERIAL`, then mount it read-only: `sudo mkdir -p /mnt/olddrive && sudo mount -o ro /dev/<DEVICE> /mnt/olddrive`. Files may belong to another user ID, so read them with `sudo`.
3. Check space on the data disk: `df -h /srv/data`.
4. `sudo apt install gddrescue tmux`, start `tmux`, then run one gentle pass that skips unreadable areas: `sudo ddrescue -f -n /mnt/olddrive/<ARCHIVE> /srv/data/scratch/<ARCHIVE> $HOME/<ARCHIVE>.map`.
5. Read the summary: rescued amount and error areas. If there are many error areas, stop and reassess.
6. Optional second pass, only if the first pass reported errors: `sudo ddrescue -f -r3 ...` with the same map file.

Verify: `gzip -t /srv/data/scratch/<ARCHIVE> && echo ok` prints `ok`. If it fails, the part before the damage can usually still be extracted.

Then unmount and detach, and stop using the drive: `sudo umount /mnt/olddrive`, then on the host `sudo qm set <VM_ID> --delete usb0`.

## 2. Install immich-go in the VM (manual)

1. Download the Linux x86_64 release and its checksums into your home folder (v0.32.0 at the time of writing; use the latest release): `curl -fsSLO https://github.com/simulot/immich-go/releases/download/<VERSION>/immich-go_Linux_x86_64.tar.gz` and the same for `checksums.txt`.
2. `sha256sum -c --ignore-missing checksums.txt` reports the archive as OK.
3. `tar -xzf immich-go_Linux_x86_64.tar.gz immich-go && sudo install immich-go /usr/local/bin/`
4. `immich-go --version` prints a version.

## 3. Create an API key (manual)

In the Immich web UI: Account Settings > API Keys > New API Key. Give it all permissions for the migration. Store it in your password manager. Delete the key when the migration is finished.

In the VM shell you use for the import, load the settings without putting the key on a command line or in the history:

- `export IMMICH_GO_UPLOAD_SERVER=http://localhost:2283`
- `read -rs IMMICH_GO_UPLOAD_API_KEY && export IMMICH_GO_UPLOAD_API_KEY`
- `export IMMICH_GO_CONCURRENT_TASKS=2` keeps the load and memory use low.
- `export IMMICH_GO_ON_ERRORS=stop` for the trial.

## 4. Fresh Google export (manual)

1. In Google Takeout, select Google Photos only, choose `.zip` files in parts of about 50GB, and create the export. Preparation takes hours or days.
2. When ready, download each part to your laptop, then copy it to a scratch folder on the VM over the VPN (`scp`), one part at a time to limit laptop disk use. Download links expire after about a week.
3. Do not extract the zips: `immich-go` reads them directly. Check free space on `/srv/data` first.

## 5. Trial import of one album (manual)

1. Dry run, which transfers nothing: `immich-go upload from-google-photos --dry-run --no-ui --from-album-name="<ALBUM>" --log-file=$HOME/trial.log /srv/data/scratch/<ZIP_FOLDER>/takeout-*.zip`. The tool indexes the whole export even for one album, so expect a wait.
2. Read the summary. Files without a matching JSON metadata file are the main thing to watch; the count should be near zero. A single unrelated unreadable metadata file is harmless. If many files are unmatched, tell the agent.
3. Run it for real: the same command without `--dry-run`.

Verify in the Immich web UI:

- The album exists and holds the expected number of photos.
- Open a few photos: the date, and the location if the photo had one, match the originals.
- `docker compose logs --since 30m immich-server` (in the `immich` folder) shows no repeated errors.
- `docker compose ps` shows every container still healthy.

Stacking is off by default (`NoStack`), which avoids a race reported for large imports.

## 6. Full import (manual)

1. Start `tmux` so a dropped SSH connection does not stop the import.
2. Set `IMMICH_GO_ON_ERRORS=continue`, then run `immich-go upload from-google-photos --no-ui --log-file=$HOME/full.log /srv/data/scratch/<ZIP_FOLDER>/takeout-*.zip`.
3. Watch `docker stats --no-stream` and `df -h /` now and then. Immich background jobs are paused during the upload and resume afterwards, so thumbnails and machine learning run for a long time afterwards. That is expected.

Verify:

- The final summary lists uploaded, server duplicates, discarded and error counts. Uploaded plus duplicates plus discarded should account for the files found in the export.
- Each album's photo count matches Google Photos.
- `grep -ci error $HOME/full.log` is zero, or each error is explained.
- Spot-check old and recent photos.

Keep the export zips until the backups are verified.

## 7. Older archives (manual)

For archives from cloud storage or a rescued drive file:

1. Cloud storage: on a machine with credentials, check the object's size and storage class (`aws s3api head-object`), create a time-limited link (`aws s3 presign`), then download in the VM with `curl -fL -C - -o <FILE> "<URL>"` so it can resume. Treat the link as a secret until it expires.
2. Verify the download: `gzip -t <FILE> && echo ok`.
3. Extract into a scratch folder on the data disk: `sudo tar -xzf <FILE> -C /srv/data/scratch/<FOLDER>`.
4. Dry run to measure what is new: `immich-go upload from-folder --dry-run --no-ui --log-file=$HOME/archive-dry.log /srv/data/scratch/<FOLDER>`. The server recognises photos it already has by content, so the summary separates new files from duplicates.
5. If there are new files, import them without `--dry-run`, and verify as in step 6. If there are none, the archive adds nothing.
6. Remove the scratch folder when done.

## 8. Music (later, after the photos are verified) (manual)

1. Restore the albums from the cloud copy into `/srv/data/music`, and make them readable by Jellyfin's user (`sudo chown -R "$(id -u):$(id -g)" /srv/data/music`).
2. Compare the album count with the source.
3. In Jellyfin, scan the Music library. The albums appear and a track plays.

## Troubleshooting imports

- Use the right subcommand: `from-google-photos` for a Google export. `from-folder` treats the zips as plain files, ignores the Google JSON metadata and creates no albums, so photos can end up without their dates, descriptions or albums.
- Always run a dry run first, and run real imports inside `tmux`.
- If a long import ends with `read/write on closed pipe` and a warning that assets "did not reach a final state", the connection to the server was lost part-way (check whether an Immich container restarted: `docker compose ps`, `dmesg | grep -i oom`). Those assets were not confirmed. The import is repeatable: fix the cause (free memory or disk), then rerun the same command; files already on the server are skipped.
- A rerun reports `metadata updated` for assets already on the server; that is expected.
- `from-google-photos` skips files with no matching JSON (`--include-unmatched` is off), so such photos keep their upload date. Find them on the upload date in the timeline and fix the date in the Immich UI.
- Check `df -h /` and `df -h /srv/data` before and during a large import.

## Drive documents (manual)

For a Google Drive export (Takeout, zip) that holds documents. Exports can also contain photo archives: send those to Immich as above, not to Nextcloud.

1. Extract the zips to a scratch folder on the data disk and record the file count and size.
2. In Nextcloud, use a non-admin account for the files. Create an app password for the import (Settings > Security > Devices & sessions) and revoke it afterwards.
3. Install `rclone`, then `rclone config`: type `webdav`, URL `http://localhost:8080/remote.php/dav/files/<USERNAME>/`, vendor `nextcloud`, your username and the app password. Run `chmod 600 ~/.config/rclone/rclone.conf`.
4. Dry run: `rclone copy <FOLDER> "nc:<DESTINATION>" --dry-run -P`, then the same without `--dry-run`, adding `--transfers 2 --checkers 2 --log-file`.

Verify: `rclone size` file count matches `find <FOLDER> -type f | wc -l`, `rclone check <FOLDER> "nc:<DESTINATION>" --size-only` reports no differences, and a few converted documents open (Docs, Sheets and Slides arrive as Office files).

To place the folders at the top level, move them up in the Nextcloud web UI (a server-side move). Do not use `rclone move`: on a name clash it merges folders and overwrites same-named files. Finish by deleting the rclone remote and the app password. Keep the extracted folder and the original zips until backups are verified.

## 9. Finish (manual)

- Delete the API key in Immich, and close the shell so the exported variables disappear.
- Remove scratch folders under `/srv/data/scratch` once the backups are verified.
- Keep any original source untouched until a restore has been tested.
