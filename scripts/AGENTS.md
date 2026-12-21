Scripts take every environment-specific value (addresses, paths, bucket names, passwords) from environment variables or arguments; never hard-code them. Defaults for sizes stay small and generic. Real env files live only on the host; commit `*.env.example` templates with placeholders.

`create-docker-vm.sh` runs on the Proxmox host. `vm/bootstrap.sh` is embedded into the cloud-init user data and runs inside the VM; keep it idempotent. Never format a disk that has any existing signature. Run `shellcheck` on every script before committing. Verification scripts (`verify-*.sh`, `vm/verify.sh`) must stay read-only and print `PASS`/`FAIL` per check; add a check there whenever a manual verification step is added to the docs.

Backup scripts must dump databases before copying, encrypt everything, exclude replaceable media, and prune old snapshots. Never put secrets on a command line.
