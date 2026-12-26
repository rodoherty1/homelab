# Plan

Status of the homelab build. Update the checkboxes as steps complete. Steps marked **(manual)** are done by the owner and must be verified before moving on.

- [x] Repository and conventions
- [x] **(manual)** Install the hypervisor host and verify it: see `install-checklist.md`
- [ ] **(manual)** Configure host notifications for warnings and errors and verify a test message
- [x] **(manual)** Provision the Docker VM and verify it: see `vm-provisioning.md`
- [x] Deploy Immich
- [x] Deploy Nextcloud
- [x] Deploy Jellyfin
- [x] **(manual)** Set up private VPN access on the host and VM: see `tailscale-setup.md`
- [ ] **(manual)** Verify the phone reaches the apps over the VPN on mobile data, and that mobile apps sync reliably
- [ ] **(manual)** Migrate existing data from the old drive and verify counts match: see `migration.md`
- [ ] Set up scheduled offsite backups and verify the repository
- [ ] **(manual)** Prepare the local backup drive after the migration and verify it mounts reliably
- [ ] Add scheduled local backups and verify
- [ ] **(manual)** Test a full restore
- [x] **(manual)** Set up the TV client and verify playback: see `tv-client.md`
- [x] Explore casting media to a TV streaming device
