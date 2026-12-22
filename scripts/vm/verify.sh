#!/usr/bin/env bash
# shellcheck disable=SC2329  # check functions are invoked indirectly through check()
# Read-only checks for the Docker VM. Run as root inside the VM.
# Expected values come from the environment; verify-docker-vm.sh prints the full command.
set -uo pipefail

: "${EXPECT_USER:?EXPECT_USER is required}"
: "${EXPECT_CORES:?EXPECT_CORES is required}"
: "${EXPECT_MEMORY_MB:?EXPECT_MEMORY_MB is required}"
: "${EXPECT_DATA_GB:?EXPECT_DATA_GB is required}"
: "${EXPECT_SWAP_MB:?EXPECT_SWAP_MB is required}"

readonly DATA_MOUNT="/srv/data"
readonly DATA_LABEL="homelab-data"
readonly DATA_DIRS="photos docs music movies"
readonly SWAP_FILE="/swapfile"
readonly MIN_PERCENT=90
readonly PERCENT=100
readonly BYTES_PER_MB=1048576
readonly SWAP_HEADER_TOLERANCE_BYTES=$BYTES_PER_MB
readonly KB_PER_MB=1024
readonly MB_PER_GB=1024

failures=0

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

cpu_is_not_generic_qemu() {
  [[ $(grep -m1 'model name' /proc/cpuinfo) != *[Qq][Ee][Mm][Uu]* ]]
}

cores_match() {
  [[ $(nproc) -eq $EXPECT_CORES ]]
}

memory_close_to_expected() {
  local total_mb
  total_mb=$(( $(awk '/^MemTotal:/ {print $2}' /proc/meminfo) / KB_PER_MB ))
  (( total_mb * PERCENT >= EXPECT_MEMORY_MB * MIN_PERCENT ))
}

data_is_labelled_ext4() {
  local source
  source="$(findmnt -no SOURCE "$DATA_MOUNT")"
  [[ $(findmnt -no FSTYPE "$DATA_MOUNT") == ext4 && $(blkid -s LABEL -o value "$source") == "$DATA_LABEL" ]]
}

data_size_close_to_expected() {
  local size_mb
  size_mb="$(df -BM --output=size "$DATA_MOUNT" | tail -n1 | tr -d ' M')"
  (( size_mb * PERCENT >= EXPECT_DATA_GB * MB_PER_GB * MIN_PERCENT ))
}

data_dirs_owned_by_user() {
  local dir
  for dir in $DATA_DIRS; do
    [[ $(stat -c %U "${DATA_MOUNT}/${dir}") == "$EXPECT_USER" ]] || return 1
  done
}

fstab_has_data_and_swap() {
  grep -q "^LABEL=${DATA_LABEL} " /etc/fstab && grep -q "^${SWAP_FILE} " /etc/fstab
}

swap_size_matches() {
  local actual expected
  actual="$(swapon --show=NAME,SIZE --bytes --noheadings | awk -v f="$SWAP_FILE" '$1 == f {print $2}')"
  expected=$(( EXPECT_SWAP_MB * BYTES_PER_MB ))
  [[ -n $actual ]] && (( actual <= expected && actual > expected - SWAP_HEADER_TOLERANCE_BYTES ))
}

docker_runs_containers() {
  docker run --rm hello-world
}

user_in_docker_group() {
  [[ " $(id -nG "$EXPECT_USER") " == *" docker "* ]]
}

password_ssh_disabled() {
  [[ $(sshd -T 2>/dev/null) == *"passwordauthentication no"* ]]
}

time_is_synchronised() {
  [[ $(timedatectl show -p NTPSynchronized --value) == yes ]]
}

cloud_init_finished_ok() {
  [[ $(cloud-init status) == *"status: done"* ]]
}

main() {
  check "CPU is the host CPU, not a generic QEMU CPU" cpu_is_not_generic_qemu
  check "CPU count is $EXPECT_CORES" cores_match
  check "Kernel supports USB devices (drive passthrough)" test -d /sys/bus/usb
  check "Memory is within ${MIN_PERCENT}% of ${EXPECT_MEMORY_MB} MB" memory_close_to_expected
  check "$DATA_MOUNT is mounted, ext4, labelled $DATA_LABEL" data_is_labelled_ext4
  check "$DATA_MOUNT size is close to ${EXPECT_DATA_GB} GB" data_size_close_to_expected
  check "Data folders exist and belong to $EXPECT_USER" data_dirs_owned_by_user
  check "fstab has the data disk and swap file" fstab_has_data_and_swap
  check "Swap file is active at ${EXPECT_SWAP_MB} MB" swap_size_matches
  check "Docker service is active" systemctl is-active --quiet docker
  check "Docker Compose plugin is installed" docker compose version
  check "Docker runs a container" docker_runs_containers
  check "$EXPECT_USER is in the docker group" user_in_docker_group
  check "Guest agent is active" systemctl is-active --quiet qemu-guest-agent
  check "Automatic updates timer is enabled" systemctl is-enabled --quiet apt-daily-upgrade.timer
  check "SSH password login is disabled" password_ssh_disabled
  check "Clock is synchronised" time_is_synchronised
  check "cloud-init finished without errors" cloud_init_finished_ok

  if (( failures == 0 )); then
    echo "All checks passed."
  else
    echo "$failures check(s) failed."
  fi
  exit "$(( failures > 0 ))"
}

main "$@"
