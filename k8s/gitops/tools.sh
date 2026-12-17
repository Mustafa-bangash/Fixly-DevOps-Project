#!/usr/bin/env bash
# Pinned operator tooling, downloaded only to /tmp by default. No installer service.
set -Eeuo pipefail
export FIXLY_TOOLS_DIR="${FIXLY_TOOLS_DIR:-/tmp/fixly-tools}"
mkdir -p "$FIXLY_TOOLS_DIR"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fetch() { curl --fail --silent --show-error --location --retry 3 "$1" -o "$2"; }
# Select one exact artifact name, then validate before invoking sha256sum.
verify_checksum() {
  local manifest=$1 artifact=$2 selected="$work/selected-checksum.txt"
  if [[ ! -s "$work/$manifest" ]]; then
    printf 'Checksum validation error for %s: missing or empty manifest %s\n' "$artifact" "$manifest" >&2
    return 1
  fi
  awk -v artifact="$artifact" '$2 == artifact { print }' "$work/$manifest" > "$selected"
  if [[ $(wc -l < "$selected") -ne 1 ]]; then
    printf 'Checksum validation error for %s: expected exactly one matching entry in %s\n' "$artifact" "$manifest" >&2
    return 1
  fi
  if ! LC_ALL=C grep -Eq '^[[:xdigit:]]{64}  ?[^[:space:]]+$' "$selected"; then
    printf 'Checksum validation error for %s: malformed SHA256 entry in %s\n' "$artifact" "$manifest" >&2
    return 1
  fi
  (cd "$work"; sha256sum --check "$work/${3:-selected-checksum.txt}")
}
fetch https://github.com/fluxcd/flux2/releases/download/v2.8.3/flux_2.8.3_linux_amd64.tar.gz "$work/flux_2.8.3_linux_amd64.tar.gz"
fetch https://github.com/fluxcd/flux2/releases/download/v2.8.3/flux_2.8.3_checksums.txt "$work/flux-checksums.txt"
verify_checksum flux-checksums.txt flux_2.8.3_linux_amd64.tar.gz
tar -xzf "$work/flux_2.8.3_linux_amd64.tar.gz" -C "$FIXLY_TOOLS_DIR" flux
fetch https://get.helm.sh/helm-v3.19.4-linux-amd64.tar.gz "$work/helm-v3.19.4-linux-amd64.tar.gz"
fetch https://get.helm.sh/helm-v3.19.4-linux-amd64.tar.gz.sha256sum "$work/helm-checksums.txt"
verify_checksum helm-checksums.txt helm-v3.19.4-linux-amd64.tar.gz helm-checksums.txt
tar -xzf "$work/helm-v3.19.4-linux-amd64.tar.gz" -C "$work" linux-amd64/helm
install -m 755 "$work/linux-amd64/helm" "$FIXLY_TOOLS_DIR/helm"
fetch https://github.com/sigstore/cosign/releases/download/v2.6.1/cosign-linux-amd64 "$work/cosign-linux-amd64"
fetch https://github.com/sigstore/cosign/releases/download/v2.6.1/cosign_checksums.txt "$work/cosign-checksums.txt"
verify_checksum cosign-checksums.txt cosign-linux-amd64
install -m 755 "$work/cosign-linux-amd64" "$FIXLY_TOOLS_DIR/cosign"
"$FIXLY_TOOLS_DIR/flux" version --client
"$FIXLY_TOOLS_DIR/helm" version --short
"$FIXLY_TOOLS_DIR/cosign" version
