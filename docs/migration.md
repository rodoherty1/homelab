# Migrate existing data

Moves photos, music and a Google Photos export from an old USB drive into the homelab. The drive stays read-only throughout, so the originals are never changed. Do not delete anything at the source until the data is verified in the homelab and backed up.

Photos and Takeout go to Immich with `immich-go`. Music is copied for Jellyfin.

## 1. Attach the drive to the VM (manual)

1. Plug the drive into the Proxmox host. On the host, find its USB ID: `lsusb` (install `usbutils` if missing). Match it by model name.
2. `sudo qm set <VM_ID> --usb0 host=<VENDOR_ID>:<PRODUCT_ID>`. If another device shares the same ID, pass the port instead: `host=<BUS>-<PORT>`.
3. In the VM, find the drive by size and model: `lsblk -o NAME,SIZE,MODEL,SERIAL`. It is not the OS disk or the data disk.
4. Mount it read-only: `sudo mkdir -p /mnt/olddrive && sudo mount -o ro /dev/<DEVICE> /mnt/olddrive`.

Verify: `findmnt /mnt/olddrive` shows the drive with `ro` among the options, and `sudo ls /mnt/olddrive` shows your folders. The files may belong to another user ID, so reading them needs `sudo`. Leave their ownership alone; the mount is read-only.

## 2. Record the source counts (manual)

For each folder you will migrate, note the size and file count so you can compare later. Use `sudo` because the files may not be readable by your user:

- `sudo du -h --max-depth=1 /mnt/olddrive | sort -h`
- `sudo find "<FOLDER>" -type f | wc -l`
- Photos and videos only: `sudo find "<FOLDER>" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.heic' -o -iname '*.mp4' -o -iname '*.mov' \) | wc -l`
- Check free space for the new data: `df -h /srv/data`.

## 3. Install immich-go in the VM (manual)

1. Download the Linux x86_64 release and its checksums into your home folder (v0.32.0 at the time of writing; use the latest release): `curl -fsSLO https://github.com/simulot/immich-go/releases/download/<VERSION>/immich-go_Linux_x86_64.tar.gz` and the same for `checksums.txt`.
2. `sha256sum -c --ignore-missing checksums.txt` reports the archive as OK.
3. `tar -xzf immich-go_Linux_x86_64.tar.gz immich-go && sudo install immich-go /usr/local/bin/`
4. `immich-go --version` prints a version.

## 4. Create an API key (manual)

In the Immich web UI: Account Settings > API Keys > New API Key. Give it all permissions for the migration. Store it in your password manager. Delete the key when the migration is finished.

In the VM shell you use for the import, load the settings without putting the key on a command line or in the history:

- `export IMMICH_GO_UPLOAD_SERVER=http://localhost:2283`
- `read -rs IMMICH_GO_UPLOAD_API_KEY && export IMMICH_GO_UPLOAD_API_KEY`
- `export IMMICH_GO_CONCURRENT_TASKS=2` keeps the load and memory use low.
- `export IMMICH_GO_ON_ERRORS=stop` for the trial.

## 5. Trial import of one album (manual)

1. Dry run, which transfers nothing: `sudo -E immich-go upload from-google-photos --dry-run --from-album-name="<ALBUM>" --log-file=$HOME/trial.log "<TAKEOUT_PATH>"`. The path is the extracted `Takeout` folder. `sudo -E` keeps your exported settings and API key while reading the drive as root.
2. Read the summary. Files without a matching JSON metadata file are the main thing to watch; the count should be near zero. If it is not, tell the agent.
3. Run it for real: the same command without `--dry-run`.

Verify in the Immich web UI:

- The album exists and holds the expected number of photos (compare with the folder count).
- Open a few photos: the date, and the location if the photo had one, match the originals.
- `docker compose logs --since 30m immich-server` (in the `immich` folder) shows no repeated errors.
- `docker compose ps` shows every container still healthy.

Stacking is off by default (`NoStack`), which avoids a race reported for large imports.

## 6. Full import (manual)

1. Install `tmux` (`sudo apt install tmux`) and start a session, so a dropped SSH connection does not stop the import.
2. Set `IMMICH_GO_ON_ERRORS=continue`, then run `sudo -E immich-go upload from-google-photos --log-file=$HOME/full.log "<TAKEOUT_PATH>"`.
3. Watch `docker stats --no-stream` now and then. Immich background jobs are paused during the upload and resume afterwards, so thumbnails and machine learning run for a long time afterwards. That is expected.

Verify:

- The final summary lists uploaded, server duplicates, discarded and error counts. Uploaded plus duplicates plus discarded should account for the files found in the source.
- Each album's photo count matches the source folder.
- `grep -ci error $HOME/full.log` is zero, or each error is explained.
- Spot-check old and recent photos.

## 7. Pictures archive (manual)

The old drive holds the pictures as a `.tar.gz` archive, which `immich-go` cannot read directly. Extract it to scratch space on the data disk, not onto the old drive.

1. Look inside first, which writes nothing: `sudo tar -tzf /mnt/olddrive/<PICTURES_ARCHIVE> | head -50`. Note the folder structure.
2. Check free space: `df -h /srv/data` shows more than the archive's extracted size.
3. `sudo mkdir -p /srv/data/scratch/pictures && sudo tar -xzf /mnt/olddrive/<PICTURES_ARCHIVE> -C /srv/data/scratch/pictures`
4. Record the file count: `sudo find /srv/data/scratch/pictures -type f | wc -l`.
5. Dry run: `sudo -E immich-go upload from-folder --dry-run --folder-as-album=FOLDER --log-file=$HOME/pictures-dry.log /srv/data/scratch/pictures`. Decide whether the folder names should become albums, then run it for real without `--dry-run`.

Verify as in step 6, then remove the scratch copy: `sudo rm -r /srv/data/scratch/pictures`.

## 8. Music (later, after the images are verified) (manual)

1. Extract straight into the music folder: `sudo tar -xzf /mnt/olddrive/<MUSIC_ARCHIVE> -C /srv/data/music`, then make it readable by Jellyfin's user: `sudo chown -R "$(id -u):$(id -g)" /srv/data/music`.
2. Compare the file count with `sudo tar -tzf /mnt/olddrive/<MUSIC_ARCHIVE> | grep -vc '/$'` and `find /srv/data/music -type f | wc -l`.
3. In Jellyfin, scan the Music library. The albums appear and a track plays.

## 9. Newer photos: a second, smaller Takeout (manual)

An older Takeout misses photos taken between its date and the day the phone started uploading to Immich.

1. In Google Takeout, select Google Photos only, choose the year folder for the current year and any albums created since the old export, and pick `.zip` files in parts of about 50GB.
2. Download the parts, then copy them to a scratch folder on the VM (for example with `scp` over the VPN). `immich-go` reads zip files directly, so do not extract them.
3. Import: `sudo -E immich-go upload from-google-photos --dry-run --log-file=$HOME/delta-dry.log /srv/data/scratch/<ZIP_FOLDER>/takeout-*.zip`, read the summary, then run it without `--dry-run`.
4. Photos Immich already has are skipped as duplicates. Verify counts as in step 6, then remove the scratch folder.

## 10. Finish (manual)

- Unmount and detach: `sudo umount /mnt/olddrive`, then on the host `sudo qm set <VM_ID> --delete usb0`.
- Delete the API key in Immich, and close the shell so the exported variables disappear.
- Keep the drive untouched until the homelab backups are verified and a restore has been tested.
