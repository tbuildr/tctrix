<p align="center">
  <img src="assets/tctrix.png" alt="tctrix logo" width="350">
</p>

# tctrix

tctrix is [vertos](https://github.com/tbuildr/vertos) rebuilt on plain
**Fedora bootc** (`quay.io/fedora/fedora-bootc:latest`) instead of Bazzite.

Same desktop: **Niri** + **Noctalia**, `greetd`/`tuigreet` login, Nix for
[Home Manager](https://github.com/tbuildr/nixhm), Brave Origin, Mullvad,
[Luciole](#file-manager-luciole) as file manager and file picker,
YubiKey tooling, Steam, a deny-by-default firewall and oo7 Secret Service. Nothing to
strip out: the base is a server image, and everything on top is listed
explicitly in `build_files/00-packages.sh` (weak dependencies off).

AMD only for now. The `GPU_VENDOR` build arg is kept so an nvidia variant can
be added later.

Built with the
[Universal Blue image-template](https://github.com/ublue-os/image-template).

> [!WARNING]
> Personal project, not official Fedora, Universal Blue, Niri or Noctalia. No
> warranty.

## What changed from vertos

| Area | vertos (Bazzite) | tctrix (Fedora bootc) |
| --- | --- | --- |
| Base | `ghcr.io/ublue-os/bazzite-gnome:stable` | `quay.io/fedora/fedora-bootc:latest` |
| Kernel / Mesa | Bazzite OGC kernel, Bazzite Mesa | Fedora kernel and Mesa (RDNA4 is upstream) |
| Video codecs | Bazzite | RPM Fusion free: `ffmpeg`, `mesa-va-drivers-freeworld` |
| Steam | RPM in the base | RPM from RPM Fusion nonfree, with `gamescope`, `mangohud`, `steam-devices` |
| Plymouth branding | client-side `rpm-ostree initramfs --enable` | baked into the image initramfs |
| Updates | `rpm-ostree upgrade` (local initramfs) | plain `bootc upgrade` |
| sshd | disabled by Bazzite | disabled in `02-services.sh` |
| Default target | graphical | set to `graphical.target` (base boots multi-user) |

Not carried over from Bazzite: the OGC kernel patches (mostly handheld
support), HDMI 2.1 output, `ujust`, umu-launcher, Bazzite's patched gamescope.

## Rebasing to tctrix

**Check first:** note your current image (`rpm-ostree status`) so you have
something to return to.

**Bootstrap trust** (first time only — tctrix's Cosign key isn't trusted
yet):

```bash
sudo rpm-ostree rebase ostree-unverified-registry:ghcr.io/tbuildr/tctrix:amd-latest
systemctl reboot
```

**Switch to the signed origin** (after booting into tctrix):

```bash
sudo rpm-ostree rebase ostree-image-signed:docker://ghcr.io/tbuildr/tctrix:amd-latest
systemctl reboot
```

**Drop the vertos local initramfs** (only if you ran vertos's Plymouth step).
rpm-ostree carries `initramfs --enable` across rebases; while it's on,
`bootc upgrade` refuses. The image now ships its own initramfs:

```bash
rpm-ostree status | grep -i initramfs     # "Initramfs: regenerate" means it's still on
sudo rpm-ostree initramfs --disable
systemctl reboot
```

From here on, `bootc` handles everything (see [Updating](#updating)).

Only rebase from a GitHub Actions run that completed **build, push, and Cosign
sign**.

### After rebasing: check

```bash
sudo ostree admin config-diff                 # M = locally modified, won't get image updates
firewall-cmd --get-default-zone               # should be tctrix
rpm-ostree kargs                              # rhgb quiet present, no Bazzite leftovers you don't want
systemctl get-default                         # graphical.target
vainfo 2>&1 | grep -E 'H264|HEVC'             # hardware decode/encode from the freeworld driver
```

`/etc` is a three-way merge per file: a file that differs from the old image's
default in content, mode, owner or SELinux label is kept as yours. See the
vertos README for the `firewalld.conf` 0600 trap — the same applies here, with
the zone renamed `tctrix`:

```bash
sudo cp /usr/etc/firewalld/firewalld.conf /etc/firewalld/firewalld.conf
sudo chmod 0644 /etc/firewalld/firewalld.conf
sudo firewall-cmd --reload
```

## Updating

```bash
sudo bootc upgrade
systemctl reboot
```

Rollback: `sudo bootc rollback`.

Flatpaks update themselves once a day, system and per-user, through
`flatpak-update-system.timer` and `flatpak-update-user.timer`. The OS is never
updated automatically.

## Steam

Steam is the RPM Fusion nonfree package, so an existing library in `~/.local/share/Steam` carries straight over. Host `gamescope` and
`mangohud` (64- and 32-bit) are in the image; launch options are unchanged.

Standalone gamescope session from a TTY (Steam fully shut down first):

```bash
gamescope -e -- steam -gamepadui
```

## Boot splash and LUKS

`build_files/03-initramfs.sh` rebuilds the image's initramfs with Plymouth
(spinner + watermark), `amdgpu` for early KMS, and `KEYMAP=uk` so the LUKS
passphrase prompt uses the UK layout. The build fails if any of those are
missing from the result. Kernel arguments (`rhgb quiet`) come from
`/usr/lib/bootc/kargs.d/10-tctrix-splash.toml`.

## Firewall and LAN hardening

Default zone `tctrix` allows inbound DHCPv6 replies only; LLMNR and mDNS are
off in systemd-resolved. Anything LAN-inbound (Steam Remote Play, etc.) needs
opening locally. The build fails if the zone isn't the default or has anything
else open.

## GPU containers (ROCm)

SELinux lets containers read and write `/dev/kfd` but not map it, which ROCm
needs. `config/selinux/tctrix_kfd.cil` allows just that, so there is no need
for the much broader `container_use_devices` boolean.

## File manager (Luciole)

[Luciole](https://github.com/noctalia-dev/pollen/tree/main/luciole) is the file manager, the Open
and Save window for other apps, and what opens for "Show in folder". It replaced
Thunar.

Fedora doesn't package it, so it comes from [Terra](https://terra.fyralabs.com/).
`config/dnf/terra.repo` keeps that narrow:

- Terra can supply `luciole` and nothing else. Its dependencies come from Fedora
  and RPM Fusion.
- The repo is off unless a command asks for it with `--enablerepo=terra`.
- Packages are checked against Terra's key from Fedora's signed
  `distribution-gpg-keys` package.

The build fails if Luciole, its file picker or its "Show in folder" service is
missing. It also fails if Terra has no Luciole for a new Fedora release yet. Nothing
is published then, so the installed image carries on as it is.

Choose it as the file picker per user
([nixhm](https://github.com/tbuildr/nixhm) already does this), keeping any lines
already under `[preferred]`:

```ini
# ~/.config/xdg-desktop-portal/niri-portals.conf
[preferred]
org.freedesktop.impl.portal.FileChooser=luciole;gtk;
```

## Secret Service (oo7)

Same as vertos: `oo7-daemon.service` is enabled globally, and `pam_oo7` in
Fedora's `/usr/lib/pam.d/greetd` unlocks the login keyring with your password.
The build fails if either is missing. Set the Flatpak Secret portal per user:

```ini
# ~/.config/xdg-desktop-portal/niri-portals.conf
org.freedesktop.impl.portal.Secret=oo7-portal;
```

## Signing

The image is signed with this repo's own Cosign key (not vertos's). Generate it
once, before the first push:

```bash
cd ~/Projects/tctrix
cosign generate-key-pair                          # writes cosign.key (gitignored) and cosign.pub
gh secret set SIGNING_SECRET < cosign.key
```

Commit `cosign.pub`; keep `cosign.key` out of the repo.

## Building locally

```bash
cd ~/Projects/tctrix
just build tctrix latest amd
just rechunk tctrix latest
```

## Credits

[Universal Blue](https://universal-blue.org/) image-template,
[Fedora bootc](https://docs.fedoraproject.org/en-US/bootc/),
[Niri](https://github.com/YaLTeR/niri),
[Noctalia and Luciole](https://github.com/noctalia-dev),
[Terra](https://terra.fyralabs.com/).
