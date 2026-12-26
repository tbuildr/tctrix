#!/usr/bin/bash

set -euxo pipefail

# Verify vertlike container images using this repository's Cosign key.
#
# Adds a sigstoreSigned requirement for ghcr.io/tbuildr/vertlike on top of
# Fedora's default policy. matchRepository covers every tag (amd-*, and any
# future variant) without touching this block.
install -d -m 0755 /etc/pki/containers /etc/containers/registries.d
install -m 0644 /tmp/vertlike.pub /etc/pki/containers/vertlike.pub
rm -f /tmp/vertlike.pub

# Podman 6 (Fedora 45) ships the default policy in /usr/share/containers, not
# /etc. The first file found wins outright (no merging), so start from the
# vendor policy and write the full result to /etc.
policy_src=/etc/containers/policy.json
if [ ! -f "${policy_src}" ]; then
  policy_src=/usr/share/containers/policy.json
fi
policy_tmp="$(mktemp)"
jq '.transports //= {} | .transports.docker //= {} | .transports.docker["ghcr.io/tbuildr/vertlike"] = [{"type":"sigstoreSigned","keyPath":"/etc/pki/containers/vertlike.pub","signedIdentity":{"type":"matchRepository"}}]' \
  "${policy_src}" >"${policy_tmp}"

jq empty "${policy_tmp}"
install -m 0644 "${policy_tmp}" /etc/containers/policy.json
rm -f "${policy_tmp}"
printf '%s\n' \
  'docker:' \
  '  ghcr.io/tbuildr/vertlike:' \
  '    use-sigstore-attachments: true' \
  >/etc/containers/registries.d/vertlike.yaml

rm -rf /tmp/vertlike-build_files
