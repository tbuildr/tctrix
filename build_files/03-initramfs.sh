#!/usr/bin/bash

set -euxo pipefail

# Rebuild the image-owned initramfs with Plymouth (spinner + vertlike
# watermark), amdgpu early KMS and the UK keymap baked in.
#
# On vertos this needed a client-side `rpm-ostree initramfs --enable` after
# every rebase, which left a local modification and blocked `bootc upgrade`.
# Here it is part of the image, so plain `bootc upgrade` works.
#
# dracut must be given the kernel version explicitly: its default is the
# running (build host) kernel. See Fedora's bootc initramfs docs.

mapfile -t kdirs < <(find /usr/lib/modules -mindepth 1 -maxdepth 1 -type d -printf '%f\n')
if [ "${#kdirs[@]}" -ne 1 ]; then
  echo "ERROR: expected one kernel in /usr/lib/modules, found: ${kdirs[*]}" >&2
  exit 1
fi
kver="${kdirs[0]}"
img="/usr/lib/modules/${kver}/initramfs.img"

plymouth-set-default-theme spinner
test "$(plymouth-set-default-theme)" = spinner

DRACUT_NO_XATTR=1 dracut --force --no-hostonly "${img}" "${kver}"

# Verify what we meant to put in. The listing goes to a file, not a variable:
# `set -x` would trace the whole listing, and that huge line made gh cut the
# rest of the CI log off.
listing="$(mktemp)"
lsinitrd "${img}" >"${listing}"
grep -q 'amdgpu.ko' "${listing}"
grep -q 'plymouth/themes/spinner/watermark.png' "${listing}"
grep -q 'cryptsetup' "${listing}"
rm -f "${listing}"
vconsole="$(lsinitrd -f etc/vconsole.conf "${img}")"
grep -qx 'KEYMAP=uk' <<<"${vconsole}"
