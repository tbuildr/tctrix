#!/usr/bin/bash

set -euxo pipefail

# greetd-home.conf creates /var/lib/greetd on first boot.
#
# The greetd package ships /usr/lib/tmpfiles.d/greetd.conf, but its entry is:
#   Z  /var/lib/greetd -    greetd greetd -   -
# `Z` only recursively fixes ownership/permissions on a path that ALREADY
# exists - it never creates one. On ostree/bootc builds the directory isn't
# there, so nothing creates it and greetd has no home. Ours uses `d`, which
# creates it:
#   d  /var/lib/greetd 0700 greetd greetd -
#
# The two files coexist rather than conflict: tmpfiles.d entries run in lexical
# order, so greetd.conf (`Z`, no-op on a missing path) runs first, then
# greetd-home.conf (`d`) creates it.
install -d -m 0755 /usr/lib/tmpfiles.d /etc/greetd /etc/nix /etc/niri
install -m 0644 /tmp/tctrix-config/greetd/greetd-home.conf /usr/lib/tmpfiles.d/greetd-home.conf
install -m 0644 /tmp/tctrix-config/greetd/config.toml /etc/greetd/config.toml
install -m 0644 /tmp/tctrix-config/niri/config.kdl /etc/niri/config.kdl
install -m 0644 /tmp/tctrix-config/nix/nix.conf /etc/nix/nix.conf
install -m 0644 /tmp/tctrix-config/systemd/nix-store-root.service \
  /usr/lib/systemd/system/nix-store-root.service
install -m 0644 /tmp/tctrix-config/systemd/nix.mount \
  /usr/lib/systemd/system/nix.mount

# Branding
install -D -m 0644 /tmp/tctrix-assets/tctrix-fastfetch.png \
  /usr/share/fastfetch/os-logo.png
install -D -m 0644 /tmp/tctrix-assets/tctrix-fastfetch.txt \
  /usr/share/fastfetch/os-logo.txt
test -d /usr/share/plymouth/themes/spinner
install -m 0644 /tmp/tctrix-assets/tctrix-plymouth.png \
  /usr/share/plymouth/themes/spinner/watermark.png

# Initramfs inputs, consumed by 03-initramfs.sh:
# - amdgpu early KMS so the splash and LUKS prompt come up on the GPU
# - UK console keymap for the LUKS passphrase (the image's initramfs is built
#   here, not on the machine, so it can't see the machine's vconsole.conf)
install -D -m 0644 /tmp/tctrix-config/dracut/50-tctrix.conf \
  /usr/lib/dracut/dracut.conf.d/50-tctrix.conf
install -m 0644 /tmp/tctrix-config/vconsole/vconsole.conf /etc/vconsole.conf

# Kernel arguments for the splash. bootc applies kargs.d on install and
# upgrade; Bazzite set these for you, fedora-bootc (a server image) does not.
install -D -m 0644 /tmp/tctrix-config/bootc/10-tctrix-splash.toml \
  /usr/lib/bootc/kargs.d/10-tctrix-splash.toml

# Flathub as a system remote (Bazzite shipped one). Machines that already
# have flathub configured keep theirs.
install -d -m 0755 /etc/flatpak/remotes.d
curl -fsSLo /etc/flatpak/remotes.d/flathub.flatpakrepo \
  https://dl.flathub.org/repo/flathub.flatpakrepo
grep -q '^\[Flatpak Repo\]' /etc/flatpak/remotes.d/flathub.flatpakrepo

# Daily Flatpak updates (Bazzite's uupd did this), for system and per-user apps
for ext in service timer; do
  install -D -m 0644 "/tmp/tctrix-config/systemd/flatpak-update-system.${ext}" \
    "/usr/lib/systemd/system/flatpak-update-system.${ext}"
  install -D -m 0644 "/tmp/tctrix-config/systemd/user/flatpak-update-user.${ext}" \
    "/usr/lib/systemd/user/flatpak-update-user.${ext}"
done

# Swap in compressed RAM (fedora-bootc has no swap at all) and inotify limits
install -D -m 0644 /tmp/tctrix-config/zram/zram-generator.conf /usr/lib/systemd/zram-generator.conf
install -D -m 0644 /tmp/tctrix-config/sysctl/80-tctrix.conf /usr/lib/sysctl.d/80-tctrix.conf
test -x /usr/lib/systemd/system-generators/zram-generator

# Firewall zone + LLMNR/mDNS off — in /usr/lib so /etc stays free for local overrides
install -D -m 0644 /tmp/tctrix-config/firewalld/tctrix.xml /usr/lib/firewalld/zones/tctrix.xml
install -D -m 0644 /tmp/tctrix-config/resolved/50-no-llmnr.conf \
  /usr/lib/systemd/resolved.conf.d/50-no-llmnr.conf

# SELinux: let ROCm containers map /dev/kfd (-n: no policy to reload in a build)
semodule -n -i /tmp/tctrix-config/selinux/tctrix_kfd.cil
modules="$(semodule -lfull)"
grep -q 'tctrix_kfd' <<<"${modules}"

rm -rf /tmp/tctrix-config /tmp/tctrix-assets
