# Host install checklist

Manual steps and how to verify them. Tick each verification before moving on.

## Before installing

- Download the Proxmox VE ISO and verify its checksum.
- Write it to a spare USB stick. Confirm the target device first; writing erases it.
- Disconnect all other external drives so the installer cannot select them.
- Back up anything on the target disk; it will be erased.
- Decide the hostname and a fixed IP. Use a wired connection.
- In the BIOS, enable CPU virtualisation and boot from USB.

## Installer

- Select the internal SSD only.
- Use ext4. Limit the root volume to a modest size and leave the data volume unrestricted, so the remainder becomes a thin pool for VM disks. Keep the default free space in the volume group.
- Set a strong root password and store it in a password manager.

## Verify the layout

- `lsblk -f`: one disk with boot, EFI and LVM partitions.
- `vgs`: one volume group with free space.
- `lvs`: `root`, `swap` and a `data` thin pool (attr starts with `twi`).
- `pvesm status`: `local` and `local-lvm` active.

## Verify the host

- The web UI loads on port 8006 from the local network only.
- The network works: the host pings an external address and resolves names.
- Virtualisation is available: `/dev/kvm` exists.
- Time is synchronised: `timedatectl`.
- Switch to the no-subscription repository, then `apt update` and `apt full-upgrade` succeed without errors. Reboot and re-check.
- After a reboot the host keeps its IP.
- Port 8006 is not forwarded on the router.
