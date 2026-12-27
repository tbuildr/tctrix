#!/usr/bin/bash

set -euxo pipefail

# Verify tctrix container images using this repository's Cosign key.
#
# Adds a sigstoreSigned requirement for ghcr.io/tbuildr/tctrix on top of
# Fedora's default policy. matchRepository covers every tag (amd-*, and any
# future variant) without touching this block.
install -d -m 0755 /etc/pki/containers /etc/containers/registries.d
install -m 0644 /tmp/tctrix.pub /etc/pki/containers/tctrix.pub
rm -f /tmp/tctrix.pub

# Podman 6 (Fedora 45) ships the default policy in /usr/share/containers, not
# /etc. The first file found wins outright (no merging), so start from the
# vendor policy and write the full result to /etc.
policy_src=/etc/containers/policy.json
if [ ! -f "${policy_src}" ]; then
  policy_src=/usr/share/containers/policy.json
fi
policy_tmp="$(mktemp)"
jq '.transports //= {} | .transports.docker //= {} | .transports.docker["ghcr.io/tbuildr/tctrix"] = [{"type":"sigstoreSigned","keyPath":"/etc/pki/containers/tctrix.pub","signedIdentity":{"type":"matchRepository"}}]' \
  "${policy_src}" >"${policy_tmp}"

jq empty "${policy_tmp}"
install -m 0644 "${policy_tmp}" /etc/containers/policy.json
rm -f "${policy_tmp}"
printf '%s\n' \
  'docker:' \
  '  ghcr.io/tbuildr/tctrix:' \
  '    use-sigstore-attachments: true' \
  >/etc/containers/registries.d/tctrix.yaml

rm -rf /tmp/tctrix-build_files
