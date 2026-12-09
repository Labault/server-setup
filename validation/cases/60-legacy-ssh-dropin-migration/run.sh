#!/usr/bin/env bash
# shellcheck disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../_lib.sh"

# Boxes converged before the drop-in was renamed carry the hardening as
# 99-server-setup.conf. On an already-hardened box the next setup must move to
# the new drop-in and remove the legacy one (backed up first), without arming
# the dead-man's switch: nothing becomes more restrictive.
LEGACY=/etc/ssh/sshd_config.d/99-server-setup.conf
DROPIN=/etc/ssh/sshd_config.d/00-server-setup.conf

box "simulate a box converged before the rename" \
  "cp /repo/templates/ssh/*-server-setup.conf $LEGACY && rm -f $DROPIN && systemctl reload ssh"
check "the legacy drop-in is in place" "$(box_ok "[ -f $LEGACY ]")"

server "converge minimal on the legacy box" "setup --profile minimal"
check "the new drop-in is installed" "$(box_ok "[ -f $DROPIN ]")"
check "the legacy drop-in is removed" "$(box_ok "[ ! -f $LEGACY ]")"
check "the legacy drop-in was backed up" \
  "$(box_ok "ls /var/backups/server-setup/*$LEGACY")"
check "nothing armed (SSH was already hardened)" "$(out_hasnt 'Anti-lockout armed')"
check "sshd is still hardened" \
  "$(box_ok "sshd -T 2>/dev/null | grep -qi '^passwordauthentication no'")"

# An arming pass leaves the legacy file next to the new one (the rollback then
# has a single file to restore). That leftover is drift: doctor reports it and
# the next setup removes it.
box "simulate the leftover of an arming pass" \
  "cp $DROPIN $LEGACY && systemctl reload ssh"
server "doctor sees the leftover" "doctor"
check "doctor flags ssh-hardening" "$(out_has '✗ ssh-hardening')"
server "converge minimal again" "setup --profile minimal"
check "the leftover legacy drop-in is removed" "$(box_ok "[ ! -f $LEGACY ]")"
check "the new drop-in is still there" "$(box_ok "[ -f $DROPIN ]")"
check "still nothing armed" "$(out_hasnt 'Anti-lockout armed')"
verdict
