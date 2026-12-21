# Docker VM provisioning

Creates the VM that runs the app containers. The script runs on the Proxmox host; cloud-init configures the VM on first boot.

## Before you run it (manual)

- Enable the **Snippets** content type on the `local` storage (Datacenter > Storage > local > Content). Verify: `pvesm status --content snippets` lists `local`.
- Install git on the host and clone this repository over HTTPS (no credentials needed).
- Copy `scripts/homelab.env.example` to `/root/homelab.env`, set `chmod 600` (owner root), and fill in real values. This file is never committed. The script refuses a file with other permissions or with leftover `<placeholder>` values.
- Have an SSH public key file on the host for the VM user.

## Run it

`sudo ./scripts/create-docker-vm.sh`

The script validates every setting first and lists all problems together (numbers, username, SSH public key, addresses and subnet, bridge, free address, snippets storage). If a step fails after the VM is created, it removes the partly built VM.

Then wait for the first boot to finish and check: `ssh <user>@<VM_IP> 'cloud-init status --wait'` reports `status: done`.

## Verify

On the host:

- `qm config <VM_ID>` shows `protection: 1`, two disks (`scsi0`, `scsi1`), `cpu: host` and `agent: enabled=1`.
- The VM shows as running in the web UI, with its IP address reported by the guest agent.

Inside the VM:

- `lscpu | grep 'Model name'` shows the host CPU, not a generic QEMU CPU. `nproc` and `free -h` match the configured cores and memory.
- `lsblk` shows the OS disk and the data disk. `findmnt /srv/data` shows the data disk mounted, and `ls /srv/data` shows the data folders.
- `swapon --show` lists the swap file.
- `docker run --rm hello-world` succeeds and `docker compose version` prints a version.
- Password SSH login is refused, and key login works.
- After `sudo reboot`, `/srv/data` is mounted again.

## Notes

- The VM is protected against accidental deletion. Destroying it also destroys its data disk, so confirm backups first and remove the protection deliberately.
- The data disk is formatted only if it is completely blank. A disk with any existing signature is never formatted.
- Troubleshooting: `cloud-init status --long` and `/var/log/cloud-init-output.log` inside the VM show what failed.
