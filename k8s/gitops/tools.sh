#!/usr/bin/env bash
# Pinned operator tooling, downloaded only to /tmp by default. No installer service.
set -Eeuo pipefail
export FIXLY_TOOLS_DIR="${FIXLY_TOOLS_DIR:-/tmp/fixly-tools}"
mkdir -p "$FIXLY_TOOLS_DIR"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fetch() { curl --fail --silent --show-error --location --retry 3 "$1" -o "$2"; }
fetch https://github.com/fluxcd/flux2/releases/download/v2.8.3/flux_2.8.3_linux_amd64.tar.gz "$work/flux_2.8.3_linux_amd64.tar.gz"
fetch https://github.com/fluxcd/flux2/releases/download/v2.8.3/flux_2.8.3_checksums.txt "$work/flux-checksums.txt"
(cd "$work"; rg ' flux_2.8.3_linux_amd64.tar.gz$' flux-checksums.txt | sha256sum --check)
tar -xzf "$work/flux_2.8.3_linux_amd64.tar.gz" -C "$FIXLY_TOOLS_DIR" flux
fetch https://get.helm.sh/helm-v3.19.4-linux-amd64.tar.gz "$work/helm-v3.19.4-linux-amd64.tar.gz"
fetch https://get.helm.sh/helm-v3.19.4-linux-amd64.tar.gz.sha256sum "$work/helm-checksums.txt"
(cd "$work"; sha256sum --check helm-checksums.txt)
tar -xzf "$work/helm-v3.19.4-linux-amd64.tar.gz" -C "$work" linux-amd64/helm
install -m 755 "$work/linux-amd64/helm" "$FIXLY_TOOLS_DIR/helm"
fetch https://github.com/sigstore/cosign/releases/download/v2.6.1/cosign-linux-amd64 "$work/cosign-linux-amd64"
fetch https://github.com/sigstore/cosign/releases/download/v2.6.1/cosign_checksums.txt "$work/cosign-checksums.txt"
(cd "$work"; rg ' cosign-linux-amd64$' cosign-checksums.txt | sha256sum --check)
install -m 755 "$work/cosign-linux-amd64" "$FIXLY_TOOLS_DIR/cosign"
"$FIXLY_TOOLS_DIR/flux" version --client
"$FIXLY_TOOLS_DIR/helm" version --short
"$FIXLY_TOOLS_DIR/cosign" version
