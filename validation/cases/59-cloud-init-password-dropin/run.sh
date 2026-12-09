#!/usr/bin/env bash
# shellcheck disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../_lib.sh"

# Cloud images (OVH's Ubuntu 26.04, and any image whose cloud-init allows
# passwords) ship /etc/ssh/sshd_config.d/50-cloud-init.conf with
# `PasswordAuthentication yes`. sshd keeps the FIRST value it reads and reads
# the drop-ins in lexical order, so a drop-in sorting after 50- loses: the
# cutover would leave password auth on. Ours must win without touching the
# cloud-init file (it belongs to cloud-init, not to us).
CLOUD_INIT=/etc/ssh/sshd_config.d/50-cloud-init.conf
PASSWORD_OFF="sshd -T 2>/dev/null | grep -qi '^passwordauthentication no'"

# Start from a fresh-image state: none of our drop-ins, cloud-init's in place.
box "un-harden + drop a cloud-init drop-in that re-enables passwords" \
  "rm -f /etc/ssh/sshd_config.d/*-server-setup.conf && printf 'PasswordAuthentication yes\n' > $CLOUD_INIT && systemctl reload ssh"
check "sshd accepts passwords before the converge" "$(box_ok "! $PASSWORD_OFF")"

server "converge minimal over the cloud-init drop-in" "setup --profile minimal"
check "ssh-hardening is satisfied" "$(out_hasnt 'ssh-hardening: still not satisfied')"
check "effective sshd config refuses passwords" "$(box_ok "$PASSWORD_OFF")"
check "effective sshd config refuses root" \
  "$(box_ok "sshd -T 2>/dev/null | grep -qi '^permitrootlogin no'")"
check "the cloud-init drop-in is left untouched" \
  "$(box_ok "grep -qx 'PasswordAuthentication yes' $CLOUD_INIT")"

# Cleanup: disarm the dead-man's switch this cutover armed, then drop the fake
# cloud-init file so the cases after us see the box they expect.
server "confirm the cutover" "confirm"
check "anti-lockout confirmed" "$(out_has 'confirmed')"
box "remove the fake cloud-init drop-in" "rm -f $CLOUD_INIT && systemctl reload ssh"
verdict
