#!/usr/bin/bash

set -euxo pipefail

# fedora-bootc boots to multi-user.target; greetd needs graphical.target.
systemctl set-default graphical.target
test "$(systemctl get-default)" = graphical.target

systemctl enable nix.mount
systemctl enable nix-daemon.service
systemctl enable greetd
systemctl enable pcscd.socket
systemctl enable mullvad-daemon.service
systemctl enable bluetooth.service
systemctl enable power-profiles-daemon.service
systemctl enable systemd-resolved.service

# Daily Flatpak updates. The OS itself is only updated by hand (bootc upgrade).
systemctl enable flatpak-update-system.timer
test "$(systemctl is-enabled flatpak-update-system.timer)" = enabled
systemctl --global enable flatpak-update-user.timer
test "$(systemctl --global is-enabled flatpak-update-user.timer)" = enabled

# SELinux denials go to /var/log/audit, where ausearch looks. Create the folder
# at boot: image /var content never reaches existing deployments.
printf 'd /var/log/audit 0700 root root -\n' >/usr/lib/tmpfiles.d/audit-tctrix.conf
systemctl enable auditd.service
test "$(systemctl is-enabled auditd.service)" = enabled

# With composefs, / is a read-only overlay that can't be remounted, so this
# always fails when /etc/fstab has an entry for / (Anaconda writes one).
# Bazzite masks it too. See Fedora atomic-desktops tracker #72.
systemctl mask systemd-remount-fs.service
test "$(readlink /etc/systemd/system/systemd-remount-fs.service)" = /dev/null

# sshd comes enabled in fedora-bootc (server image). Nothing can reach it
# through the tctrix zone anyway; don't run it at all.
systemctl disable sshd.service
# (a bare `! cmd` never trips set -e, hence the if)
if systemctl is-enabled --quiet sshd.service; then
  echo "ERROR: sshd.service still enabled" >&2
  exit 1
fi

# Secret Service. Fedora 45 replaced gnome-keyring with oo7. oo7-daemon has no
# D-Bus activation by design and only gnome-session starts it, so enable it for
# every user session: pam_oo7 (in greetd's PAM stack) hands the login password
# to it at login. See linux-credentials/oo7#603.
systemctl --global enable oo7-daemon.service
test -L /etc/systemd/user/default.target.wants/oo7-daemon.service
# Fedora's greetd package carries pam_oo7 since greetd-0.10.3-10.fc45
# (rhbz#2527654). Bazzite provided it before; fail if Fedora ever drops it.
grep -q 'pam_oo7' /usr/lib/pam.d/greetd

# gcr ships GNOME's ssh-agent socket. The session uses Home Manager's ssh-agent
# (YubiKey askpass), so mask gcr's to avoid a second, keyless agent.
systemctl --global mask gcr-ssh-agent.socket gcr-ssh-agent.service
test "$(readlink /etc/systemd/user/gcr-ssh-agent.socket)" = /dev/null

# ClamAV signatures for clamscan-host (Home Manager). clamav-filesystem creates
# clamupdate via sysusers.d, but ships /var/lib/clamav only as image /var
# content, which existing deployments never receive: create it at boot.
printf 'd /var/lib/clamav 0755 clamupdate clamupdate -\n' >/usr/lib/tmpfiles.d/clamav-tctrix.conf
systemctl enable clamav-freshclam.service

# --- firewall: tctrix zone as default; fail the build if it isn't ---
systemctl enable firewalld.service
grep -q '^DefaultZone=' /etc/firewalld/firewalld.conf
sed -i 's/^DefaultZone=.*/DefaultZone=tctrix/' /etc/firewalld/firewalld.conf
firewall-offline-cmd --check-config
test "$(firewall-offline-cmd --get-default-zone)" = tctrix
test "$(firewall-offline-cmd --zone=tctrix --list-services)" = dhcpv6-client
test -z "$(firewall-offline-cmd --zone=tctrix --list-ports)"
grep -qx 'LLMNR=no' /usr/lib/systemd/resolved.conf.d/50-no-llmnr.conf
