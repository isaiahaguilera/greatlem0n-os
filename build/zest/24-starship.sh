#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest starship Prompt
###############################################################################
# The shell prompt. Not in Fedora's repos, so zest downloads the upstream
# release and installs /usr/bin/starship (inventory section 5, Shell prompt
# and aliases). On by default since 2026-12-06, with its stock look, in
# interactive bash and fish (/etc/profile.d/greatlem0n-starship.sh and
# /usr/share/fish/vendor_conf.d/greatlem0n-starship.fish); a user's own
# `starship init` (the maintainer's dotfiles) runs after and wins.
#
# The pin is the sha256 of the release's .sha256 file, not of the tarball:
# starship's .sha256 files hold only the hash (no filename), so that is the
# value Renovate can compute for a new release. The build checks the .sha256
# file against the pin, then the tarball against the hash inside it.
#
# Renovate updates the version and pin together (.github/renovate.json5,
# regex manager for build/zest/*.sh). Checked in build/zest/99-checks.sh.
###############################################################################

# renovate: datasource=github-release-attachments depName=starship/starship
STARSHIP_VERSION=v1.28.0
STARSHIP_CHECKSUM_FILE_SHA256=08b42548cdd9689e798237d974f26de26669ed7727c9109520fda4937bf6abc1

asset=starship-x86_64-unknown-linux-gnu.tar.gz
url="https://github.com/starship/starship/releases/download/${STARSHIP_VERSION}"
work="$(mktemp -d)"
curl -fsSL --retry 3 -o "$work/$asset.sha256" "$url/$asset.sha256"
echo "${STARSHIP_CHECKSUM_FILE_SHA256}  $work/$asset.sha256" | sha256sum -c -
curl -fsSL --retry 3 -o "$work/$asset" "$url/$asset"
echo "$(head -c 64 "$work/$asset.sha256")  $work/$asset" | sha256sum -c -
tar -xzf "$work/$asset" -C "$work"
install -Dm0755 "$work/starship" /usr/bin/starship
rm -rf "$work"

echo "Zest starship complete!"
