# Private VPN access (Tailscale)

Remote access to the homelab goes only through the VPN. Nothing is forwarded on the router.

Install Tailscale on the hypervisor host and on the Docker VM, as two separate nodes. The host stays reachable for management even when the VM is down.

## Before you start (manual)

- Remove stale devices left by the previous host install: admin console > Machines, remove the old entry. Otherwise the new host gets a numbered name.

## Install and connect (manual, on the host and again on the VM)

1. `curl -fsSL https://tailscale.com/install.sh | sh`
2. `sudo tailscale up --hostname=<NAME>`, then open the URL it prints in a browser and approve the device.
3. In the admin console, open Machines, and for each server node choose **Disable key expiry**. Otherwise the node drops off the tailnet when its key expires.

## Verify

- `tailscale status` on the node lists your other devices and shows no errors.
- The client device (laptop or phone) must itself be connected to the VPN. "Could not connect" from a client usually means its VPN is off.
- `tailscale ip -4` prints the node's VPN address.
- From your laptop: `ping <NAME>` works, and each app opens over the VPN name (`http://<NAME>:<PORT>`).
- From a phone on mobile data with the VPN app connected: the apps open. Turn the VPN off and confirm they no longer open.
- The router has no port forwards.

## After the VM joins

Nextcloud only answers trusted names. Add the VPN name:

- `docker compose exec -u www-data app php occ config:system:get trusted_domains` lists the current entries and their numbers.
- `docker compose exec -u www-data app php occ config:system:set trusted_domains <NEXT_NUMBER> --value=<NAME>`

## HTTPS (later)

Enable MagicDNS and HTTPS certificates in the admin console DNS settings. Then `sudo tailscale serve --https=<PORT> http://localhost:<APP_PORT>` serves an app over HTTPS with a managed certificate. Update Nextcloud's trusted domains and URL settings, and use the HTTPS address in the phone apps.
