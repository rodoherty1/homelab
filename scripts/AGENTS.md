Scripts take every environment-specific value (addresses, paths, bucket names, passwords) from environment variables or arguments; never hard-code them.

Backup scripts must dump databases before copying, encrypt everything, exclude replaceable media, and prune old snapshots. Never put secrets on a command line.
