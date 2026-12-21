# syntax=docker/dockerfile:1.7
# DevOps tooling: vault, aws-cli, jq, git, python3, docker CLI, tfswitch.
# Base is plain Alpine: hashicorp/vault stops at 1.21.4 and we only need the client.

ARG ALPINE_VERSION=3.25

FROM alpine:${ALPINE_VERSION}

# Newest Vault CE with published binaries; 1.21.5+ are Enterprise-only.
ARG VAULT_VERSION=1.21.4

# Pinned release tags; upstream install.sh verifies each tarball's checksum.
ARG TFSWITCH_VERSION=1.22.0
ARG TFSWITCH_INSTALL_SHA256=4e007eed8c12d154fdc3acbaf46cb4b1f64fb07445a9af51d209a1be300eeeb5

# uid 100 / gid 1000 matches the vault-ultilities chart securityContext.
RUN addgroup -g 1000 vault \
 && adduser -D -S -u 100 -G vault -h /home/vault -s /bin/sh vault \
 && mkdir -p /home/vault \
 && chown vault:vault /home/vault

# libc6-compat is kept for glibc-linked helpers pulled in by git and curl.
# tfswitch and the Vault CLI are static Go binaries.
# binutils is stripped again in the Vault step: it is only needed for `strip`.
RUN apk add --no-cache \
      ca-certificates \
      libcap \
      libc6-compat \
      dumb-init \
      su-exec \
      tzdata \
      git \
      python3 \
      jq \
      docker-cli \
      aws-cli \
      unzip \
      curl \
      binutils

# Vault CLI; hashes are the published SHA256SUMS values for this release.
RUN set -eux; \
    arch="$(uname -m)"; \
    case "${arch}" in \
      x86_64)  tf_arch="amd64"; tf_sha256="889b681990fe221b884b7932fa9c9dd0ee9811b9349554f1aa287ab63c9f3dae" ;; \
      aarch64) tf_arch="arm64"; tf_sha256="1104ef701aad16e104e2e7b4d2a02a6ec993237559343f3097ac63a00b42e85d" ;; \
      *) echo "unsupported architecture: ${arch}"; exit 1 ;; \
    esac; \
    zip_file="/tmp/vault_${VAULT_VERSION}_linux_${tf_arch}.zip"; \
    wget -qO "${zip_file}" "https://releases.hashicorp.com/vault/${VAULT_VERSION}/vault_${VAULT_VERSION}_linux_${tf_arch}.zip"; \
    echo "${tf_sha256}  ${zip_file}" | sha256sum -c -; \
    unzip -j -o -q "${zip_file}" vault -d /usr/local/bin; \
    rm -f "${zip_file}"; \
    strip -s /usr/local/bin/vault; \
    vault version

# binutils was only needed for strip; removing it drops ~40 MiB of tooling.
RUN apk del binutils

# tfswitch via upstream install.sh; the script is hash-pinned, and it verifies
# the release tarball against the checksums file published with that release.
RUN set -eux; \
    wget -qO /tmp/tfswitch-install.sh "https://raw.githubusercontent.com/warrensbox/terraform-switcher/v${TFSWITCH_VERSION}/install.sh"; \
    echo "${TFSWITCH_INSTALL_SHA256}  /tmp/tfswitch-install.sh" | sha256sum -c -; \
    TMPDIR=/tmp/tfswitch-build mkdir -p /tmp/tfswitch-build; \
    TMPDIR=/tmp/tfswitch-build BINDIR=/usr/local/bin sh /tmp/tfswitch-install.sh "${TFSWITCH_VERSION}"; \
    rm -rf /tmp/tfswitch-build /tmp/tfswitch-install.sh; \
    tfswitch --help >/dev/null

# tgswitch was dropped: 0.6.0 is the last upstream release and carries 66
# HIGH/CRITICAL CVEs with no fix available (Go 1.18.3 stdlib).

# Patch every Alpine package last, so additions above are covered too.
RUN apk upgrade --no-cache
# Group-writable so non-root CI jobs can install Terraform there. Must run
# after the install steps: their `install -d` resets the directory mode.
RUN chgrp vault /usr/local/bin \
 && chmod g+w /usr/local/bin

# Explicit, so PATH does not depend on the base image's shell defaults.
ENV PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

# Explicit HOME so the Vault CLI token helper has a writable location.
ENV HOME=/home/vault

USER vault

WORKDIR /home/vault

ENTRYPOINT [ "/bin/sh" ]
