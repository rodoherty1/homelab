#!/usr/bin/env bash
# Creates the Docker VM on a Proxmox host. Run as root on the host.
# Settings come from the environment or the env file (see homelab.env.example).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly ENV_FILE="${HOMELAB_ENV_FILE:-/root/homelab.env}"
readonly ENV_FILE_PERMS_PATTERN='^root:(600|400)$'
readonly PLACEHOLDER_PATTERN='^[^#]*[<>]'

readonly OCTET_BITS=8
readonly OCTET_MAX=255
readonly IPV4_BITS=32
readonly IPV4_MASK_ALL=$((0xFFFFFFFF))
readonly MIN_HOST_PREFIX=8
readonly MAX_HOST_PREFIX=30
readonly MIN_VM_ID=100
readonly PING_COUNT=1
readonly PING_TIMEOUT_SECONDS=1
readonly USERNAME_PATTERN='^[a-z_][a-z0-9_-]{0,31}$'
readonly PUBLIC_KEY_PATTERN='^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp[0-9]+|sk-ssh-ed25519@openssh\.com|sk-ecdsa-sha2-nistp256@openssh\.com) [A-Za-z0-9+/=]+( .*)?$'
readonly KIB_PER_MIB=1024

die() {
  echo "error: $*" >&2
  exit 1
}

check_env_file() {
  [[ $(stat -c '%U:%a' "$ENV_FILE") =~ $ENV_FILE_PERMS_PATTERN ]] \
    || die "$ENV_FILE must be owned by root with mode 600 (sudo chown root: and chmod 600)"
  local placeholders
  placeholders="$(grep -nE "$PLACEHOLDER_PATTERN" "$ENV_FILE" || true)"
  [[ -z $placeholders ]] \
    || die "$ENV_FILE still contains placeholders (remove < and >):"$'\n'"$placeholders"
}

if [[ -f $ENV_FILE ]]; then
  check_env_file
  # shellcheck source=/dev/null
  source "$ENV_FILE"
fi

readonly SSH_PUBLIC_KEY_FILE="${SSH_PUBLIC_KEY_FILE:-}"
readonly VM_IP_CIDR="${VM_IP_CIDR:-}"
readonly VM_GATEWAY="${VM_GATEWAY:-}"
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

VM_CREATED=0
ERRORS=()

is_positive_int() {
  [[ $1 =~ ^[0-9]+$ ]] && (( 10#$1 > 0 ))
}

is_ipv4() {
  local ip=$1 octet
  [[ $ip =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
  local IFS=.
  for octet in $ip; do
    (( 10#$octet <= OCTET_MAX )) || return 1
  done
}

is_ipv4_cidr() {
  [[ $1 =~ ^([0-9.]+)/([0-9]+)$ ]] || return 1
  local ip=${BASH_REMATCH[1]} prefix=${BASH_REMATCH[2]}
  is_ipv4 "$ip" && (( 10#$prefix >= MIN_HOST_PREFIX && 10#$prefix <= MAX_HOST_PREFIX ))
}

ip_to_int() {
  local a b c d
  IFS=. read -r a b c d <<<"$1"
  echo $(( (10#$a << (OCTET_BITS * 3)) | (10#$b << (OCTET_BITS * 2)) | (10#$c << OCTET_BITS) | 10#$d ))
}

ip_in_subnet() {
  local ip=$1 cidr=$2 net prefix mask
  net=${cidr%/*}
  prefix=${cidr#*/}
  mask=$(( (IPV4_MASK_ALL << (IPV4_BITS - 10#$prefix)) & IPV4_MASK_ALL ))
  (( ($(ip_to_int "$ip") & mask) == ($(ip_to_int "$net") & mask) ))
}

is_host_address() {
  local cidr=$1 ip prefix host_mask host
  ip=${cidr%/*}
  prefix=${cidr#*/}
  host_mask=$(( ~(IPV4_MASK_ALL << (IPV4_BITS - 10#$prefix)) & IPV4_MASK_ALL ))
  host=$(( $(ip_to_int "$ip") & host_mask ))
  (( host != 0 && host != host_mask ))
}

is_public_key_file() {
  local lines
  lines="$(grep -c . "$1" || true)"
  (( lines == 1 )) && grep -qE "$PUBLIC_KEY_PATTERN" "$1"
}

add_error() {
  ERRORS+=("$*")
}

validate_integers() {
  local name
  for name in VM_ID VM_CORES VM_MEMORY_MB OS_DISK_GB DATA_DISK_GB SWAP_SIZE_MB; do
    is_positive_int "${!name}" || add_error "$name must be a positive whole number (got '${!name}')"
  done
  if is_positive_int "$VM_ID" && (( 10#$VM_ID < MIN_VM_ID )); then
    add_error "VM_ID must be at least $MIN_VM_ID"
  fi
}

validate_user() {
  [[ $VM_USER =~ $USERNAME_PATTERN ]] || add_error "VM_USER '$VM_USER' is not a valid Linux username"
  [[ $VM_USER != root ]] || add_error "VM_USER must not be root"
}

validate_ssh_key() {
  if [[ -z $SSH_PUBLIC_KEY_FILE ]]; then
    add_error "SSH_PUBLIC_KEY_FILE is required"
  elif [[ ! -r $SSH_PUBLIC_KEY_FILE ]]; then
    add_error "cannot read SSH_PUBLIC_KEY_FILE ($SSH_PUBLIC_KEY_FILE)"
  elif ! is_public_key_file "$SSH_PUBLIC_KEY_FILE"; then
    add_error "$SSH_PUBLIC_KEY_FILE must contain exactly one SSH public key line (never a private key)"
  fi
}

validate_network() {
  if [[ -z $VM_IP_CIDR ]]; then
    add_error "VM_IP_CIDR is required (an address like <ip>/<prefix>, or $DHCP)"
    return
  fi
  [[ $VM_IP_CIDR == "$DHCP" ]] && return
  if ! is_ipv4_cidr "$VM_IP_CIDR"; then
    add_error "VM_IP_CIDR '$VM_IP_CIDR' is not a valid IPv4 address with prefix"
  elif ! is_host_address "$VM_IP_CIDR"; then
    add_error "VM_IP_CIDR '$VM_IP_CIDR' is a network or broadcast address; use a host address such as <ip>/<prefix>"
  elif [[ -z $VM_GATEWAY ]]; then
    add_error "VM_GATEWAY is required unless VM_IP_CIDR is $DHCP"
  elif ! is_ipv4 "$VM_GATEWAY"; then
    add_error "VM_GATEWAY '$VM_GATEWAY' is not a valid IPv4 address"
  elif ! ip_in_subnet "$VM_GATEWAY" "$VM_IP_CIDR"; then
    add_error "VM_GATEWAY $VM_GATEWAY is not in the same network as $VM_IP_CIDR"
  elif [[ $VM_GATEWAY == "${VM_IP_CIDR%/*}" ]]; then
    add_error "VM_IP_CIDR must not be the same address as VM_GATEWAY"
  fi
  if [[ -n $VM_NAMESERVER ]] && ! is_ipv4 "$VM_NAMESERVER"; then
    add_error "VM_NAMESERVER '$VM_NAMESERVER' is not a valid IPv4 address"
  fi
}

validate_repo_url() {
  [[ -z $REPO_URL || $REPO_URL =~ ^https:// ]] || add_error "REPO_URL must start with https://"
}

validate_config() {
  validate_integers
  validate_user
  validate_ssh_key
  validate_network
  validate_repo_url
  if (( ${#ERRORS[@]} > 0 )); then
    printf 'error: %s\n' "${ERRORS[@]}" >&2
    exit 1
  fi
}

check_host() {
  [[ $EUID -eq 0 ]] || die "run as root (for example with sudo)"
  command -v qm >/dev/null || die "qm not found; run this on the Proxmox host"
  [[ -d /sys/class/net/$BRIDGE ]] || die "network bridge $BRIDGE not found"
  if qm status "$VM_ID" >/dev/null 2>&1; then
    die "VM $VM_ID already exists"
  fi
  pvesm status --storage "$STORAGE" >/dev/null 2>&1 || die "storage $STORAGE not found"
  local storage_listing host_memory_kib
  storage_listing="$(pvesm status --content snippets --storage "$SNIPPET_STORAGE" 2>/dev/null | awk 'NR>1')"
  [[ -n $storage_listing ]] \
    || die "enable 'Snippets' content on storage $SNIPPET_STORAGE (Datacenter > Storage)"
  host_memory_kib="$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)"
  (( VM_MEMORY_MB * KIB_PER_MIB < host_memory_kib )) \
    || die "VM_MEMORY_MB ($VM_MEMORY_MB) is not less than the host's total memory"
  if [[ $VM_IP_CIDR != "$DHCP" ]] && ping -c "$PING_COUNT" -W "$PING_TIMEOUT_SECONDS" "${VM_IP_CIDR%/*}" >/dev/null 2>&1; then
    die "${VM_IP_CIDR%/*} already answers ping; choose a free address"
  fi
}

base64_oneline() {
  base64 | tr -d '\n'
}

ipconfig_arg() {
  if [[ $VM_IP_CIDR == "$DHCP" ]]; then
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

cleanup() {
  local status=$?
  if (( status != 0 && VM_CREATED == 1 )); then
    echo "cleaning up partially created VM $VM_ID" >&2
    qm destroy "$VM_ID" --purge --destroy-unused-disks 1 \
      || echo "cleanup failed; remove VM $VM_ID by hand" >&2
  fi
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
  VM_CREATED=1
  qm set "$VM_ID" --scsi0 "${STORAGE}:0,import-from=${IMAGE_DIR}/${IMAGE_FILE},discard=on,iothread=1"
  qm disk resize "$VM_ID" scsi0 "${OS_DISK_GB}G"
  qm set "$VM_ID" --scsi1 "${STORAGE}:${DATA_DISK_GB},discard=on,iothread=1,serial=${DATA_DISK_SERIAL}"
  qm set "$VM_ID" --ide2 "${STORAGE}:cloudinit" --boot order=scsi0 --serial0 socket --vga serial0 \
    --ipconfig0 "$(ipconfig_arg)" "${nameserver_args[@]}" \
    --cicustom "user=${SNIPPET_STORAGE}:snippets/${snippet_file}"
  qm set "$VM_ID" --protection 1
  VM_CREATED=0
}

main() {
  validate_config
  check_host
  fetch_image
  trap cleanup EXIT
  create_vm
  qm start "$VM_ID"
  echo "VM $VM_ID started. Wait for first boot, then: ssh ${VM_USER}@<VM_IP> 'cloud-init status --wait'"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  main "$@"
fi
