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

Two read-only scripts cover the checks. Run them after the first boot, and again after a reboot.

1. On the host: `sudo ./scripts/verify-docker-vm.sh` checks the VM's settings (running, protection, CPU type, agent, cores, memory, disk sizes, address). It then prints the exact command for step 2.
2. From a machine that can SSH to the VM, run the printed command. It checks inside the VM: host CPU, cores, memory, the data disk (ext4, label, size, folders and ownership), fstab, swap, Docker and Compose and a test container, the docker group, the guest agent, automatic updates, password SSH disabled, clock sync and cloud-init status.

Each line shows `PASS` or `FAIL`, and the exit code is non-zero if anything failed.

Still manual: key login from your own machine works, and `sudo reboot` followed by step 2 passes (the mounts and swap come back).

## Grow the data disk (manual)

Needs free space in the storage pool: check the pool's size and usage first (`sudo lvs`). Thin volumes can be over-provisioned; keep the total provisioned size well below the pool size.

1. On the host: `sudo qm resize <VM_ID> scsi1 +<GROWTH>G`, then `sudo qm config <VM_ID> | grep scsi1` shows the new size.
2. In the VM: `lsblk -f` shows the disk at the new size (if not, rescan: `echo 1 | sudo tee /sys/class/block/<DEV>/device/rescan`). The filesystem sits directly on the disk, so no partition step is needed.
3. In the VM: `sudo resize2fs /dev/<DEV>` (online, while mounted).
4. Set `DATA_DISK_GB` in `/root/homelab.env` to the new size, so `verify-docker-vm.sh` and any rebuild use it.

Verify: `df -h /srv/data` shows the new size and free space, `findmnt /srv/data` is unchanged, and `docker compose ps` shows healthy containers. Do not run filesystem commands on the host for this disk.

## Notes

- The VM is protected against accidental deletion. Destroying it also destroys its data disk, so confirm backups first and remove the protection deliberately.
- The data disk is formatted only if it is completely blank. A disk with any existing signature is never formatted.
- Troubleshooting: `cloud-init status --long` and `/var/log/cloud-init-output.log` inside the VM show what failed.
