# vertlike — vertos rebuilt on plain Fedora bootc instead of Bazzite.
#
# AMD only for now. GPU_VENDOR is kept as a build arg so an nvidia variant can
# be added later without restructuring; 00-packages.sh rejects anything but amd.
#
#   AMD:    --build-arg BASE_IMAGE=quay.io/fedora/fedora-bootc \
#           --build-arg GPU_VENDOR=amd
#
# BASE_TAG=latest tracks the current stable Fedora release (Fedora moves
# `latest` to the new release at GA), the same way vertos tracked Bazzite
# stable.
ARG BASE_IMAGE=quay.io/fedora/fedora-bootc
ARG BASE_TAG=latest
FROM ${BASE_IMAGE}:${BASE_TAG}

# Redeclared post-FROM: ARGs above FROM don't carry into the build stage.
ARG GPU_VENDOR=amd

# Cache mounts removed - currently broken on GH Actions ubuntu-24.04 runners
# with rootless buildah (crun permission denied on bundle dir creation).
# Revisit once upstream/runner resolves it.
RUN dnf5 config-manager setopt keepcache=1

# Copy repo files to /tmp
COPY build_files/ /tmp/vertlike-build_files/
COPY config/ /tmp/vertlike-config/
COPY assets/ /tmp/vertlike-assets/
COPY --chmod=0644 ./cosign.pub /tmp/vertlike.pub

RUN /tmp/vertlike-build_files/00-packages.sh "${GPU_VENDOR}"

RUN /tmp/vertlike-build_files/01-config-files.sh

RUN /tmp/vertlike-build_files/02-services.sh

RUN /tmp/vertlike-build_files/03-initramfs.sh

RUN /tmp/vertlike-build_files/04-cosign.sh

RUN bootc container lint
