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
- On the network page, read the address, prefix, gateway and DNS before confirming. The gateway must be on the same network as the address; the installer may prefill wrong values.

## Verify the layout

- `lsblk -f`: one disk with boot, EFI (FAT32) and LVM partitions.
- `vgs`: one volume group with free space.
- `lvs`: `root`, `swap` and a `data` thin pool (attr starts with `twi`).
- `pvesm status`: `local` and `local-lvm` active.

## Verify the network

- `ip -br a`: the bridge (`vmbr0`) is up and carries the host address; an unused Wi-Fi interface may be down.
- `ip route`: the default route points at the router through the bridge.
- Ping in order: the router, an external address, then a hostname. The first failure shows which layer is wrong.
- If the gateway or address is wrong, fix `/etc/network/interfaces`, update `/etc/hosts` so the hostname maps to the host address, then run `ifreload -a`.

## Verify the host

- The web UI loads on port 8006 from the local network only.
- Virtualisation is available: `/dev/kvm` exists.
- Time is synchronised: `timedatectl`.
- Disable both enterprise repositories (Proxmox VE and Ceph) and enable the no-subscription repository. A "not signed" error from `apt update` usually means an enterprise repository is still enabled and returning 401.
- `apt update` and `apt full-upgrade` succeed. Reboot.
- After the reboot: the host keeps its address and default route, and `lvs` and `pvesm status` are unchanged.
- Port 8006 is not forwarded on the router.

## Notifications

- Create a matcher for warning, error and unknown severities only, pointing at a target you read.
- Send a test notification and confirm it arrives.
