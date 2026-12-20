Commits may be made directly to `main`; a feature branch and pull request are not required.

This repository is public. Never add personal or identifying information, or anything that helps an attacker target the homelab. This includes names, email addresses, usernames, locations, IP addresses, hostnames, domain names, network layout, ports, serial numbers, credentials, keys, tokens, VPN node or network identifiers, and cloud account IDs or bucket names. Keep hardware, network and backup descriptions generic. Use placeholders such as `<HOST_IP>` in committed files and keep real values in a password manager or git-ignored files.

Secrets and environment-specific values never go in git. Real `.env` files are git-ignored; commit `.env.example` templates with placeholders only.

The README is for humans and stays high-level. Agent instructions live in `AGENTS.md` files placed next to the files they concern. Keep this root file for repo-wide rules only.
