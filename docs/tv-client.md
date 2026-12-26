# TV client

A small single-board computer running Kodi with the JellyCon add-on plays films from Jellyfin on the TV. It only decodes; the server sends files unchanged (Direct Play).

## Constraints

- Keep films H.264. The board and common casting dongles cannot decode HEVC; a film they cannot play makes Jellyfin re-encode in software, which maxes the server CPU.
- Use the wired network and the server's LAN address. The client is not on the VPN.

## Set up (manual)

1. Write a LibreELEC image for the board to an SD card (check the target device before writing; it erases the card).
2. Connect HDMI and Ethernet, boot, and complete the first-run wizard.
3. In Kodi: Settings > File manager > Add source, enter `https://kodi.jellyfin.org`, and name it. JellyCon is not in Kodi's default repository.
4. Settings > Add-ons > Install from zip file (enable Unknown sources if asked), choose that source, install `repository.jellyfin.kodi.zip`.
5. Add-ons > Install from repository > Kodi Jellyfin Add-ons > Video add-ons > JellyCon. Enter `http://<VM_IP>:8096` and sign in. Do not use the Jellyfin for Kodi add-on; it syncs the library into Kodi's database and is heavy for a small board.
6. Open films via Add-ons > Video add-ons > JellyCon. Putting it on the home screen needs a skin with custom menu items; the default skin may not support it.

## Verify

- A film plays with picture and sound.
- The TV remote controls Kodi over HDMI-CEC (enable the TV's CEC setting).
- During playback on the VM, `pgrep -a ffmpeg` prints nothing (only the shell's own match, if you grep instead) and `docker stats --no-stream` shows Jellyfin near idle.
- Optional: in Jellyfin Dashboard > Users, turn off video transcoding for this user so an unsupported file errors instead of loading the CPU.

## Idle photo slideshow (optional)

The community add-on `screensaver.immich.slideshow` runs as a Kodi screensaver and shows Immich photos when the TV is idle.

- Use a dedicated Immich API key with only `asset.read`, `asset.view`, `asset.download` and `album.read`. Revoke it if the add-on is removed. Leave the add-on's database option off.
- Server URL has no `/api` suffix. Choose it under Settings > Interface > Screensaver and use Preview to test; settings are only read when it starts, so errors appear only then.
- Use a release newer than 1.2.0 (older ones fail against current Immich with a `withExif` validation error).
- Zip installs never auto-update; update by hand. If Kodi rejects a zip, unpack it into Kodi's add-ons folder over SSH and restart Kodi.

## Casting

Casting from the Jellyfin web client works only in Chrome-based browsers, from the server's LAN address, with the plain-HTTP origin allowed in Chrome's insecure-origin flag and Local Network access granted to the browser on macOS. The web cast controls are unreliable and can leave an encode running; prefer the TV client.
