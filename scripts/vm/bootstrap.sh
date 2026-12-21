#!/usr/bin/env bash
# Runs inside the VM on first boot (via cloud-init). Idempotent.
# Settings are read from /etc/homelab-bootstrap.env.
set -euo pipefail

readonly CONFIG_FILE="/etc/homelab-bootstrap.env"
readonly SWAP_FILE="/swapfile"
readonly BYTES_PER_MB=1048576
readonly DOCKER_KEYRING="/etc/apt/keyrings/docker.asc"
readonly DOCKER_SOURCES="/etc/apt/sources.list.d/docker.sources"
readonly DOCKER_GPG_URL="https://download.docker.com/linux/debian/gpg"
readonly DOCKER_REPO_URL="https://download.docker.com/linux/debian"
readonly AUTO_UPGRADES_FILE="/etc/apt/apt.conf.d/20auto-upgrades"

# shellcheck source=/dev/null
source "$CONFIG_FILE"
readonly DATA_DISK_SERIAL="${DATA_DISK_SERIAL:-homelabdata}"

log() {
  echo "bootstrap: $*"
}

find_data_device() {
  lsblk -dno PATH,SERIAL | awk -v serial="$DATA_DISK_SERIAL" '$2 == serial {print $1}' | head -n1
}

is_blank_device() {
  [[ -z $(wipefs --noheadings --output TYPE "$1") ]]
}

setup_data_disk() {
  local device
  device="$(find_data_device)"
  [[ -n $device ]] || { log "data disk with serial $DATA_DISK_SERIAL not found"; exit 1; }
  if is_blank_device "$device"; then
    log "formatting blank data disk $device"
    mkfs.ext4 -L "$DATA_LABEL" "$device"
  fi
  [[ $(blkid -s LABEL -o value "$device") == "$DATA_LABEL" ]] \
    || { log "$device is not labelled $DATA_LABEL; refusing to use it"; exit 1; }
  grep -q "^LABEL=${DATA_LABEL} " /etc/fstab \
    || echo "LABEL=${DATA_LABEL} ${DATA_MOUNT} ext4 defaults,nofail 0 2" >>/etc/fstab
  mkdir -p "$DATA_MOUNT"
  mountpoint -q "$DATA_MOUNT" || mount "$DATA_MOUNT"
  local dir
  for dir in $DATA_DIRS; do
    mkdir -p "${DATA_MOUNT}/${dir}"
  done
  chown "${VM_USER}:" "${DATA_MOUNT}"/*
}

setup_swap() {
  if [[ ! -f $SWAP_FILE ]]; then
    log "creating swap file"
    fallocate -l "$((SWAP_SIZE_MB * BYTES_PER_MB))" "$SWAP_FILE"
    chmod 600 "$SWAP_FILE"
    mkswap "$SWAP_FILE" >/dev/null
  fi
  grep -q "^${SWAP_FILE} " /etc/fstab || echo "${SWAP_FILE} none swap sw 0 0" >>/etc/fstab
  [[ $(swapon --show=NAME --noheadings) == *"$SWAP_FILE"* ]] || swapon "$SWAP_FILE"
}

install_docker() {
  local codename
  # shellcheck source=/dev/null
  codename="$(. /etc/os-release && echo "$VERSION_CODENAME")"
  if ! command -v docker >/dev/null; then
    log "installing Docker"
    install -m 0755 -d "$(dirname "$DOCKER_KEYRING")"
    curl -fsSL "$DOCKER_GPG_URL" -o "$DOCKER_KEYRING"
    chmod a+r "$DOCKER_KEYRING"
    cat >"$DOCKER_SOURCES" <<EOF
Types: deb
URIs: ${DOCKER_REPO_URL}
Suites: ${codename}
Components: stable
Signed-By: ${DOCKER_KEYRING}
EOF
    apt-get update
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  fi
  systemctl enable --now docker
  usermod -aG docker "$VM_USER"
}

enable_security_updates() {
  printf 'APT::Periodic::Update-Package-Lists "1";\nAPT::Periodic::Unattended-Upgrade "1";\n' >"$AUTO_UPGRADES_FILE"
}

clone_repo() {
  [[ -n $REPO_URL ]] || return 0
  [[ -d $REPO_DIR ]] && return 0
  git clone "$REPO_URL" "$REPO_DIR"
  chown -R "${VM_USER}:" "$REPO_DIR"
}

main() {
  setup_data_disk
  setup_swap
  install_docker
  enable_security_updates
  clone_repo
  log "done"
}

main "$@"
