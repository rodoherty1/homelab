#cloud-config
hostname: @@VM_HOSTNAME@@
manage_etc_hosts: true
ssh_pwauth: false
users:
  - name: @@VM_USER@@
    groups: [sudo]
    shell: /bin/bash
    sudo: ALL=(ALL) NOPASSWD:ALL
    lock_passwd: true
    ssh_authorized_keys:
      - @@SSH_PUBLIC_KEY@@
package_update: true
package_upgrade: true
packages:
  - ca-certificates
  - curl
  - git
  - qemu-guest-agent
  - unattended-upgrades
write_files:
  - path: /etc/homelab-bootstrap.env
    permissions: "0644"
    encoding: b64
    content: @@BOOTSTRAP_ENV_B64@@
  - path: /usr/local/sbin/homelab-bootstrap
    permissions: "0755"
    encoding: b64
    content: @@BOOTSTRAP_SCRIPT_B64@@
runcmd:
  - systemctl enable --now qemu-guest-agent
  - /usr/local/sbin/homelab-bootstrap
