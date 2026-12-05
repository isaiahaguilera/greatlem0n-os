#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest starship Prompt
###############################################################################
# The shell prompt. Not in Fedora's repos, so zest downloads the upstream
# release, checks it against the pinned sha256 and installs /usr/bin/starship
# (inventory section 5, Shell prompt and aliases). Nothing turns it on: the
# maintainer's dotfiles run `starship init` for zsh and fish.
#
# Renovate updates the version and sha256 together (.github/renovate.json5,
# regex manager for build/zest/*.sh). Checked in build/zest/99-checks.sh.
###############################################################################

# renovate: datasource=github-release-attachments depName=starship/starship
STARSHIP_VERSION=v1.27.0
STARSHIP_SHA256=3b94758850901717eb36aa1b53f8492c1322506ec6d41273bc6151e79ed8e4a1

work="$(mktemp -d)"
curl -fsSL --retry 3 -o "$work/starship.tar.gz" \
    "https://github.com/starship/starship/releases/download/${STARSHIP_VERSION}/starship-x86_64-unknown-linux-gnu.tar.gz"
echo "${STARSHIP_SHA256}  $work/starship.tar.gz" | sha256sum -c -
tar -xzf "$work/starship.tar.gz" -C "$work"
install -Dm0755 "$work/starship" /usr/bin/starship
rm -rf "$work"

echo "Zest starship complete!"
