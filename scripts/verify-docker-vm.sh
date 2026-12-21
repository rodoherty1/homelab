#!/usr/bin/env bash
# Read-only checks of the Docker VM from the Proxmox host. Run as root on the host.
# Reads the same env file as create-docker-vm.sh, then prints the command for the in-VM checks.
set -euo pipefail

VERIFY_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly VERIFY_DIR
# shellcheck source=create-docker-vm.sh
source "$VERIFY_DIR/create-docker-vm.sh"

failures=0
vm_config=""

check() {
  local description=$1
  shift
  if "$@" >/dev/null 2>&1; then
    printf 'PASS  %s\n' "$description"
  else
    printf 'FAIL  %s\n' "$description"
    failures=$((failures + 1))
  fi
}

config_has() {
  grep -Eq "$1" <<<"$vm_config"
}

vm_is_running() {
  [[ $(qm status "$VM_ID") == *running* ]]
}

vm_ip_matches() {
  config_has "^ipconfig0: (.*,)?ip=${VM_IP_CIDR}(,|\$)"
}

main() {
  [[ $EUID -eq 0 ]] || die "run as root (for example with sudo)"
  vm_config="$(qm config "$VM_ID")"

  check "VM $VM_ID is running" vm_is_running
  check "Protection is on" config_has '^protection: 1'
  check "CPU type is host" config_has '^cpu: host'
  check "Guest agent is enabled" config_has '^agent: (1|enabled=1)'
  check "Starts on boot" config_has '^onboot: 1'
  check "Cores are $VM_CORES" config_has "^cores: ${VM_CORES}\$"
  check "Memory is $VM_MEMORY_MB MB" config_has "^memory: ${VM_MEMORY_MB}\$"
  check "OS disk is ${OS_DISK_GB}G" config_has "^scsi0: .*size=${OS_DISK_GB}G"
  check "Data disk is ${DATA_DISK_GB}G" config_has "^scsi1: .*size=${DATA_DISK_GB}G"
  check "Data disk has the expected serial" config_has "^scsi1: .*serial=${DATA_DISK_SERIAL}"
  check "IP address matches the settings" vm_ip_matches

  if (( failures == 0 )); then
    echo "Host checks passed."
  else
    echo "$failures host check(s) failed."
  fi

  echo
  echo "Now run the in-VM checks from a machine that can SSH to the VM:"
  echo "  ssh -i <KEY> ${VM_USER}@<VM_IP> 'sudo env EXPECT_USER=${VM_USER} EXPECT_CORES=${VM_CORES} EXPECT_MEMORY_MB=${VM_MEMORY_MB} EXPECT_DATA_GB=${DATA_DISK_GB} EXPECT_SWAP_MB=${SWAP_SIZE_MB} bash -s' < scripts/vm/verify.sh"
  exit "$(( failures > 0 ))"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  main "$@"
fi
