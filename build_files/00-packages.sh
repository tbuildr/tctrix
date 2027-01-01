#!/usr/bin/bash

set -euxo pipefail

# GPU vendor comes in as $1 from the Containerfile RUN line.
# Fail loudly rather than silently building the wrong variant.
GPU_VENDOR="${1:?GPU_VENDOR not passed - expected 'amd'}"

case "${GPU_VENDOR}" in
amd) ;;
nvidia)
  echo "ERROR: tctrix has no nvidia variant yet" >&2
  exit 1
  ;;
*)
  echo "ERROR: unknown GPU_VENDOR '${GPU_VENDOR}'" >&2
  exit 1
  ;;
esac

# fedora-bootc ships /opt as a symlink into /var/opt, same as Bazzite did.
# Content installed there (Brave, Mullvad) is only copied into /var on a
# machine whose /var is still empty, so on real deployments it silently goes
# missing. Make /opt a real directory so it is part of the versioned image,
# like /usr.
if [ -L /opt ]; then
  rm -f /opt
fi
mkdir -p /opt

# --- Third party repos ---
# RPM Fusion free: full ffmpeg and mesa-va-drivers-freeworld (Fedora's own
# Mesa leaves out H.264/HEVC VA-API). RPM Fusion nonfree: steam.
#
# The release RPMs come from a URL, where dnf skips signature checks by
# default. Take RPM Fusion's keys from Fedora's own signed package and make
# dnf check the release RPMs against them.
dnf5 install -y --setopt=install_weak_deps=False distribution-gpg-keys
for repo in free nonfree; do
  rpmkeys --import \
    "/usr/share/distribution-gpg-keys/rpmfusion/RPM-GPG-KEY-rpmfusion-${repo}-fedora-$(rpm -E %fedora)"
done
dnf5 install -y --setopt=localpkg_gpgcheck=1 \
  "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm" \
  "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm"
curl -fsSLo /etc/yum.repos.d/brave-browser.repo \
  https://brave-browser-rpm-release.s3.brave.com/brave-browser.repo
curl -fsSLo /etc/yum.repos.d/mullvad.repo \
  https://repository.mullvad.net/rpm/stable/mullvad.repo
install -m 0644 /tmp/tctrix-config/dnf/terra.repo /etc/yum.repos.d/terra.repo
test -s "/usr/share/distribution-gpg-keys/terra/RPM-GPG-KEY-terra$(rpm -E %fedora)"

# fedora-bootc is a server image: iptables-services (firewalld does this job)
# and an enabled sshd (disabled in 02-services.sh).
if rpm -q iptables-services >/dev/null; then
  dnf5 remove -y --no-autoremove iptables-services
fi

# Latest packages on top of the base snapshot. The kernel is excluded: a
# second kernel under /usr/lib/modules breaks the initramfs step and
# `bootc container lint`. The kernel moves with the fedora-bootc base image.
dnf5 upgrade -y --refresh --exclude='kernel*'

# Weak deps OFF, everything listed explicitly. fedora-bootc is a server base,
# and niri's Recommends pull in gnome-keyring (D-Bus activated, would race
# oo7 for org.freedesktop.secrets) plus mako/waybar/swaylock that Noctalia
# replaces. If a Noctalia widget is missing a backend, add that package here.
INSTALL_PKGS=(
  # GPU, firmware, video
  amd-gpu-firmware
  amd-ucode-firmware
  libva-utils
  mesa-dri-drivers.x86_64
  mesa-vulkan-drivers.x86_64
  nvtop
  radeontop
  rocm-smi
  rocminfo
  vulkan-loader
  vulkan-tools

  # Audio
  pipewire
  pipewire-alsa
  pipewire-pulseaudio
  pipewire-utils
  rtkit
  wireplumber

  # Session: niri + Noctalia, greetd/tuigreet, oo7 Secret Service
  greetd
  niri
  noctalia
  oo7-daemon
  oo7-portal
  pam_oo7
  tuigreet
  wl-clipboard
  xdg-desktop-portal
  xdg-desktop-portal-gnome
  xdg-desktop-portal-gtk
  xdg-user-dirs
  xwayland-satellite

  # Desktop plumbing Bazzite used to provide
  audit
  bluez
  distrobox
  fastfetch
  firewalld
  flatpak
  glibc-langpack-en
  gvfs
  just
  NetworkManager-wifi
  plymouth
  plymouth-theme-spinner
  power-profiles-daemon
  systemd-resolved
  toolbox
  udisks2
  upower
  zram-generator

  # Helpers for Luciole, the file manager, which comes from Terra further down:
  # icons, encrypted archives, video, picture and PDF previews, Open in Terminal
  7zip
  adwaita-icon-theme
  ffmpegthumbnailer
  glycin-loaders
  hicolor-icon-theme
  poppler-utils
  xdg-terminal-exec

  # Fonts
  adwaita-mono-fonts
  adwaita-sans-fonts
  google-noto-color-emoji-fonts
  google-noto-sans-fonts

  # Gaming. steam is i686 and pulls its 32-bit libs as hard deps; the 32-bit
  # Mesa drivers and MangoHud layer are listed because weak deps are off.
  # Name the arch on both: with a plain name next to its .i686 twin, only the
  # 32-bit mesa-vulkan-drivers ended up in the image, and no game could start.
  gamescope
  mangohud.x86_64
  mangohud.i686
  mesa-dri-drivers.i686
  mesa-vulkan-drivers.i686
  steam
  steam-devices

  # Carried over from vertos
  alacritty
  brave-origin
  clamav
  clamav-freshclam
  fish
  fuzzel
  gh
  kitty
  libayatana-appindicator-gtk3
  mullvad-vpn
  nix
  nix-daemon
  nix-legacy
  pam-u2f
  pamu2fcfg
  pcsc-lite
  pcsc-tools
  podman-compose
  strace
  yubikey-manager
)

dnf5 install -y --setopt=install_weak_deps=False "${INSTALL_PKGS[@]}"

# Codecs from RPM Fusion. --allowerasing swaps out ffmpeg-free and
# mesa-va-drivers, which conflict with these.
dnf5 install -y --setopt=install_weak_deps=False --allowerasing \
  ffmpeg \
  mesa-va-drivers-freeworld \
  mesa-vulkan-drivers.x86_64
rpm -q mesa-va-drivers-freeworld ffmpeg steam \
  mesa-dri-drivers.{x86_64,i686} \
  mesa-vulkan-drivers.{x86_64,i686} \
  mangohud.{x86_64,i686}
test -e /usr/lib64/libvulkan_radeon.so

# Luciole: file manager, and the Open and Save windows for other apps. Fedora
# doesn't have it yet. Anything it needs comes from Fedora, as the Terra repo is
# limited to this one package. nixhm's niri-portals.conf picks it as file chooser.
dnf5 install -y --setopt=install_weak_deps=False --enablerepo=terra luciole
rpm -q luciole
test -e /usr/share/xdg-desktop-portal/portals/luciole.portal
test -e /usr/share/dbus-1/services/dev.noctalia.luciole.FileManager1.service

# fedora-bootc only ships the C locales (glibc-minimal-langpack).
locales="$(locale -a)"
grep -qix 'en_GB.utf8' <<<"${locales}"

# Podman 6.2.0 cannot start --read-only containers with mounted secrets under
# crun 1.31 (podman #30301, fixed in 6.2.1). Kept from vertos as a guard.
podman_ver=$(rpm -q --qf '%{VERSION}' podman)
if [ "$(printf '%s\n' 6.2.1 "${podman_ver}" | sort -V | head -n1)" != 6.2.1 ]; then
  echo "ERROR: podman ${podman_ver} is older than 6.2.1 (read-only containers with secrets fail)" >&2
  exit 1
fi

# Exactly one kernel, or 03-initramfs.sh and bootc lint will fail later and
# less clearly.
mapfile -t kdirs < <(find /usr/lib/modules -mindepth 1 -maxdepth 1 -type d)
if [ "${#kdirs[@]}" -ne 1 ]; then
  echo "ERROR: expected one kernel in /usr/lib/modules, found: ${kdirs[*]}" >&2
  exit 1
fi

# Game controllers: xpad (Xbox-style pads, including the Flydigi Vader) is in
# kernel-modules-extra, which fedora-bootc leaves out. It must match the image's
# kernel exactly. The updates repo only keeps the newest kernel, so fall back to
# Fedora's archive repo when the base image is a little behind.
kver="$(basename "${kdirs[0]}")"
extra="kernel-modules-extra-${kver}"
if ! dnf5 install -y --setopt=install_weak_deps=False "${extra}"; then
  dnf5 install -y --setopt=install_weak_deps=False fedora-repos-archive
  dnf5 install -y --setopt=install_weak_deps=False "${extra}"
  dnf5 remove -y --no-autoremove fedora-repos-archive
fi
rpm -q "${extra}"
# The package's scriptlet may write an initramfs here; 03-initramfs.sh builds ours.
rm -f "/boot/initramfs-${kver}.img"
depmod -a "${kver}"
# The Vader's puck shows up as this Xbox 360 pad. It must resolve to xpad.
pad_driver="$(modprobe -S "${kver}" -R 'usb:v045Ep028Ed0104dcFFdscFFdpFFicFFisc5Dip01in00')"
grep -qx 'xpad' <<<"${pad_driver}"

# Clean dnf5 cache — needed since we no longer use --mount=type=cache
# (rootless buildah cache mounts currently broken on GH Actions runners)
dnf5 clean all
