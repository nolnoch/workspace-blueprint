#!/usr/bin/env bash
# bootstrap-grayboard.sh VERSION [INSTALL_DIR]
#
# Installs the grayboard bus binary at an explicit, verified version and registers it with Claude Code as a
# user-scope stdio MCP server. VERSION is required: look up the latest release live first
#   gh release list -R nolnoch/grayboard -L 1
# and pass its tag (e.g. v2.4.2). Never pin a version from memory.
#
# Steps: download grayboard-<os>-<arch> and SHA256SUMS from the release, verify the checksum, install to
# INSTALL_DIR (default ~/.local/bin), run `grayboard setup --local --no-register` (local-machine bus, no
# auto-registration into other agent CLIs), then `claude mcp add --scope user grayboard -- <bin> mcp`.
# Idempotent: an existing registration is replaced.
set -euo pipefail

VERSION=${1:?usage: bootstrap-grayboard.sh VERSION [INSTALL_DIR]  (look up: gh release list -R nolnoch/grayboard -L 1)}
DEST=${2:-$HOME/.local/bin}
REPO=nolnoch/grayboard

case "$(uname -s)" in Linux) os=linux ;; Darwin) os=darwin ;; *) echo "unsupported OS $(uname -s)" >&2; exit 1 ;; esac
case "$(uname -m)" in x86_64|amd64) arch=x64 ;; aarch64|arm64) arch=arm64 ;; *) echo "unsupported arch $(uname -m)" >&2; exit 1 ;; esac
asset="grayboard-$os-$arch"

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
base="https://github.com/$REPO/releases/download/$VERSION"
curl -fsSL -o "$tmp/$asset" "$base/$asset"
curl -fsSL -o "$tmp/SHA256SUMS" "$base/SHA256SUMS"
if command -v sha256sum >/dev/null; then sumcheck=(sha256sum -c -); else sumcheck=(shasum -a 256 -c -); fi
( cd "$tmp" && grep " $asset\$" SHA256SUMS | "${sumcheck[@]}" ) || { echo "checksum mismatch for $asset $VERSION" >&2; exit 1; }

mkdir -p "$DEST"
install -m 0755 "$tmp/$asset" "$DEST/grayboard"
got=$("$DEST/grayboard" --version)
[[ "v$got" == "$VERSION" || "$got" == "$VERSION" ]] || { echo "installed binary reports $got, wanted $VERSION" >&2; exit 1; }

"$DEST/grayboard" setup --local --no-register --yes
claude mcp remove --scope user grayboard >/dev/null 2>&1 || true
claude mcp add --scope user grayboard -- "$DEST/grayboard" mcp
echo "grayboard $got installed at $DEST/grayboard and registered (user scope)"
