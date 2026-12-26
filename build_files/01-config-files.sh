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
install -m 0644 /tmp/vertlike-config/greetd/greetd-home.conf /usr/lib/tmpfiles.d/greetd-home.conf
install -m 0644 /tmp/vertlike-config/greetd/config.toml /etc/greetd/config.toml
install -m 0644 /tmp/vertlike-config/niri/config.kdl /etc/niri/config.kdl
install -m 0644 /tmp/vertlike-config/nix/nix.conf /etc/nix/nix.conf
install -m 0644 /tmp/vertlike-config/systemd/nix-store-root.service \
  /usr/lib/systemd/system/nix-store-root.service
install -m 0644 /tmp/vertlike-config/systemd/nix.mount \
  /usr/lib/systemd/system/nix.mount

# Branding
install -D -m 0644 /tmp/vertlike-assets/vertlike-fastfetch.png \
  /usr/share/fastfetch/os-logo.png
install -D -m 0644 /tmp/vertlike-assets/vertlike-fastfetch.txt \
  /usr/share/fastfetch/os-logo.txt
test -d /usr/share/plymouth/themes/spinner
install -m 0644 /tmp/vertlike-assets/vertlike-plymouth.png \
  /usr/share/plymouth/themes/spinner/watermark.png

# Initramfs inputs, consumed by 03-initramfs.sh:
# - amdgpu early KMS so the splash and LUKS prompt come up on the GPU
# - UK console keymap for the LUKS passphrase (the image's initramfs is built
#   here, not on the machine, so it can't see the machine's vconsole.conf)
install -D -m 0644 /tmp/vertlike-config/dracut/50-vertlike.conf \
  /usr/lib/dracut/dracut.conf.d/50-vertlike.conf
install -m 0644 /tmp/vertlike-config/vconsole/vconsole.conf /etc/vconsole.conf

# Kernel arguments for the splash. bootc applies kargs.d on install and
# upgrade; Bazzite set these for you, fedora-bootc (a server image) does not.
install -D -m 0644 /tmp/vertlike-config/bootc/10-vertlike-splash.toml \
  /usr/lib/bootc/kargs.d/10-vertlike-splash.toml

# Flathub as a system remote (Bazzite shipped one). Machines that already
# have flathub configured keep theirs.
install -d -m 0755 /etc/flatpak/remotes.d
curl -fsSLo /etc/flatpak/remotes.d/flathub.flatpakrepo \
  https://dl.flathub.org/repo/flathub.flatpakrepo
grep -q '^\[Flatpak Repo\]' /etc/flatpak/remotes.d/flathub.flatpakrepo

# Firewall zone + LLMNR/mDNS off — in /usr/lib so /etc stays free for local overrides
install -D -m 0644 /tmp/vertlike-config/firewalld/vertlike.xml /usr/lib/firewalld/zones/vertlike.xml
install -D -m 0644 /tmp/vertlike-config/resolved/50-no-llmnr.conf \
  /usr/lib/systemd/resolved.conf.d/50-no-llmnr.conf
rm -rf /tmp/vertlike-config /tmp/vertlike-assets
