#!/usr/bin/env bash
# Creates the Docker VM on a Proxmox host. Run as root on the host.
# Settings come from the environment or the env file (see homelab.env.example).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly ENV_FILE="${HOMELAB_ENV_FILE:-/root/homelab.env}"

if [[ -f $ENV_FILE ]]; then
  # shellcheck source=/dev/null
  source "$ENV_FILE"
fi

readonly VM_ID="${VM_ID:-100}"
readonly VM_NAME="${VM_NAME:-docker}"
readonly VM_HOSTNAME="${VM_HOSTNAME:-$VM_NAME}"
readonly VM_USER="${VM_USER:-admin}"
readonly VM_CORES="${VM_CORES:-2}"
readonly VM_MEMORY_MB="${VM_MEMORY_MB:-4096}"
readonly OS_DISK_GB="${OS_DISK_GB:-20}"
readonly DATA_DISK_GB="${DATA_DISK_GB:-100}"
readonly SWAP_SIZE_MB="${SWAP_SIZE_MB:-2048}"
readonly STORAGE="${STORAGE:-local-lvm}"
readonly SNIPPET_STORAGE="${SNIPPET_STORAGE:-local}"
readonly BRIDGE="${BRIDGE:-vmbr0}"
readonly VM_NAMESERVER="${VM_NAMESERVER:-}"
readonly REPO_URL="${REPO_URL:-}"
readonly DHCP="dhcp"

readonly DATA_DISK_SERIAL="homelabdata"
readonly DATA_DISK_GLOB="/dev/disk/by-id/*${DATA_DISK_SERIAL}*"
readonly DATA_LABEL="homelab-data"
readonly DATA_MOUNT="/srv/data"
readonly DATA_DIRS="photos docs music movies"
readonly REPO_DIR="/opt/homelab"

readonly IMAGE_BASE_URL="https://cloud.debian.org/images/cloud/trixie/latest"
readonly IMAGE_FILE="debian-13-genericcloud-amd64.qcow2"
readonly IMAGE_DIR="/var/lib/vz/template/cache"

die() {
  echo "error: $*" >&2
  exit 1
}

require_var() {
  [[ -n ${!1:-} ]] || die "$1 is required (set it in $ENV_FILE)"
}

base64_oneline() {
  base64 | tr -d '\n'
}

ipconfig_arg() {
  if [[ ${VM_IP_CIDR:-} == "$DHCP" ]]; then
    echo "ip=$DHCP"
  else
    echo "ip=${VM_IP_CIDR},gw=${VM_GATEWAY}"
  fi
}

bootstrap_env() {
  cat <<EOF
DATA_DISK_GLOB="$DATA_DISK_GLOB"
DATA_LABEL="$DATA_LABEL"
DATA_MOUNT="$DATA_MOUNT"
DATA_DIRS="$DATA_DIRS"
SWAP_SIZE_MB="$SWAP_SIZE_MB"
VM_USER="$VM_USER"
REPO_URL="$REPO_URL"
REPO_DIR="$REPO_DIR"
EOF
}

render_user_data() {
  local text ssh_key env_b64 script_b64
  ssh_key="$(<"$SSH_PUBLIC_KEY_FILE")"
  env_b64="$(bootstrap_env | base64_oneline)"
  script_b64="$(base64_oneline <"$SCRIPT_DIR/vm/bootstrap.sh")"
  text="$(<"$SCRIPT_DIR/vm/user-data.yaml.tpl")"
  text=${text//@@VM_HOSTNAME@@/$VM_HOSTNAME}
  text=${text//@@VM_USER@@/$VM_USER}
  text=${text//@@SSH_PUBLIC_KEY@@/$ssh_key}
  text=${text//@@BOOTSTRAP_ENV_B64@@/$env_b64}
  text=${text//@@BOOTSTRAP_SCRIPT_B64@@/$script_b64}
  printf '%s\n' "$text"
}

check_preconditions() {
  [[ $EUID -eq 0 ]] || die "run as root (for example with sudo)"
  command -v qm >/dev/null || die "qm not found; run this on the Proxmox host"
  require_var SSH_PUBLIC_KEY_FILE
  require_var VM_IP_CIDR
  [[ -r $SSH_PUBLIC_KEY_FILE ]] || die "cannot read $SSH_PUBLIC_KEY_FILE"
  if [[ $VM_IP_CIDR != "$DHCP" ]]; then
    require_var VM_GATEWAY
  fi
  if qm status "$VM_ID" >/dev/null 2>&1; then
    die "VM $VM_ID already exists"
  fi
  pvesm status --storage "$STORAGE" >/dev/null 2>&1 || die "storage $STORAGE not found"
  local storage_listing
  storage_listing="$(pvesm status --content snippets --storage "$SNIPPET_STORAGE" 2>/dev/null | awk 'NR>1')"
  [[ -n $storage_listing ]] \
    || die "enable 'Snippets' content on storage $SNIPPET_STORAGE (Datacenter > Storage)"
}

fetch_image() {
  mkdir -p "$IMAGE_DIR"
  (
    cd "$IMAGE_DIR"
    curl -fsSLO "$IMAGE_BASE_URL/SHA512SUMS"
    if ! grep " ${IMAGE_FILE}\$" SHA512SUMS | sha512sum -c --status 2>/dev/null; then
      curl -fSL -o "$IMAGE_FILE" "$IMAGE_BASE_URL/$IMAGE_FILE"
      grep " ${IMAGE_FILE}\$" SHA512SUMS | sha512sum -c -
    fi
  )
}

create_vm() {
  local snippet_file="${VM_NAME}-user-data.yaml"
  local snippet_path nameserver_args=()
  snippet_path="$(pvesm path "${SNIPPET_STORAGE}:snippets/${snippet_file}")"
  mkdir -p "$(dirname "$snippet_path")"
  render_user_data >"$snippet_path"
  chmod 600 "$snippet_path"

  if [[ -n $VM_NAMESERVER ]]; then
    nameserver_args=(--nameserver "$VM_NAMESERVER")
  fi

  qm create "$VM_ID" --name "$VM_NAME" --ostype l26 --cores "$VM_CORES" --cpu host \
    --memory "$VM_MEMORY_MB" --scsihw virtio-scsi-single \
    --net0 "virtio,bridge=${BRIDGE}" --agent enabled=1 --onboot 1
  qm set "$VM_ID" --scsi0 "${STORAGE}:0,import-from=${IMAGE_DIR}/${IMAGE_FILE},discard=on,iothread=1"
  qm disk resize "$VM_ID" scsi0 "${OS_DISK_GB}G"
  qm set "$VM_ID" --scsi1 "${STORAGE}:${DATA_DISK_GB},discard=on,iothread=1,serial=${DATA_DISK_SERIAL}"
  qm set "$VM_ID" --ide2 "${STORAGE}:cloudinit" --boot order=scsi0 --serial0 socket --vga serial0 \
    --ipconfig0 "$(ipconfig_arg)" "${nameserver_args[@]}" \
    --cicustom "user=${SNIPPET_STORAGE}:snippets/${snippet_file}"
  qm set "$VM_ID" --protection 1
}

main() {
  check_preconditions
  fetch_image
  create_vm
  qm start "$VM_ID"
  echo "VM $VM_ID started. Wait for first boot, then: ssh ${VM_USER}@<VM_IP> 'cloud-init status --wait'"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  main "$@"
fi