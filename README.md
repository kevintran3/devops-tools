# DevOps tools
A collections of DevOps tools

## Image contents

| Tool | Notes |
|------|-------|
| `vault` | Vault CLI (client only). Pinned to `1.21.4` — newest Vault CE with published binaries. |
| `aws` | AWS CLI v2, from the Alpine community repo. |
| `jq`, `git`, `python3` | Base scripting tooling. |
| `docker` | Docker CLI only. This image does **not** run a Docker daemon. |
| `tfswitch` | terraform-switcher, pinned to `v1.22.0`. |
| `unzip`, `tar`, `wget`, `curl` | Used by the install steps and by `components/terraform-install.yml`. |

`tgswitch` was removed: `0.6.0` is the last upstream release and carries 66
HIGH/CRITICAL CVEs with no fix available. No consumer in this repo used it.

Base image is Alpine 3.25. Terraform is **not** in this image:
`components/terraform-install.yml` downloads the pinned CLI and verifies it
against HashiCorp's published `SHA256SUMS`.

## Runtime user

Runs as the unprivileged `vault` user (uid 100, gid 1000), matching the
`vault-ultilities` chart (`runAsNonRoot`, `runAsUser: 100`, `runAsGroup: 1000`).

The name matches the upstream `hashicorp/vault` image convention. Functionally
the name is irrelevant — what matters is that uid/gid 100/1000 are baked in so
the chart's `securityContext` resolves correctly.

`/usr/local/bin` is group-writable by gid 1000 so that non-root CI jobs can
install Terraform into it. Set `TERRAFORM_INSTALL_DIR` to override.

## Supply chain

Every downloaded artefact is verified against a published checksum before install:

- Vault CLI — the SHA-256 values published in `vault_<version>_SHA256SUMS`,
  pinned per architecture in the `Dockerfile`
- `tfswitch` — the upstream `install.sh` is pinned by SHA-256, and it in turn
  verifies the release tarball against the `*_checksums.txt` published with
  that release

The upstream `install.sh` is fetched from `raw.githubusercontent.com` at a pinned
release tag, checksum-verified, and only then executed — it is never piped
straight to a shell.

## Publishing

CI publishes on every push to `main`, on version tags, and nightly.

| Tag | When |
|-----|------|
| `latest` | default branch, rolling |
| `<version>` | version tag, e.g. `0.0.2` |
| `nightly-<date>` | nightly builds |

The `vault-ultilities` chart pins a **version tag**, not `latest`: with
`imagePullPolicy: IfNotPresent` a mutable tag means nodes keep running the
cached image, so security fixes never reach the running CronJob.

## CI checks

- **Trivy (blocking)** — scans OS packages for `HIGH`/`CRITICAL` and fails the
  job. These are the ones `apk upgrade` can fix. Currently 0 findings.
- **Trivy (advisory)** — full scan including the Go binaries. It cannot fail
  the build: `vault` and `tfswitch` embed vendor dependencies that cannot be
  patched from this repo. Current baseline is 97 HIGH/CRITICAL findings
  (66 in `vault`, 31 in `tfswitch`).
- **SBOM** — CycloneDX JSON, uploaded as a build artifact.

To refresh pinned versions, bump the `ARG`s at the top of `Dockerfile`; the
checksum blocks fail the build on mismatch.

## Image size

The Vault CLI dominates the image: the upstream binary is 517 MB, of which
~139 MB is Go debug symbols and the symbol table. `strip -s` removes them,
taking the binary to 378 MB with no functional change.

| | Image size |
|---|---|
| Previous image (Alpine + node/serverless) | ~2.1 GB |
| Current image | 832 MiB (amd64), 806 MiB (arm64) |

`binutils` is installed only to run `strip` and removed again in a later layer.
