#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest Nerd Font Symbols
###############################################################################
# The icon font that starship, eza and the terminal use for symbols. Fedora
# doesn't package it; Bluefin uses the che/nerd-fonts COPR. Zest downloads the
# upstream release instead (decided 2026-12-05), checks it against the pinned
# sha256 and installs the same files the COPR package does:
#   /usr/share/fonts/nerd-fonts/SymbolsNerdFont{,Mono}-Regular.ttf
#   /usr/share/fontconfig/conf.avail/10-nerd-font-symbols.conf, linked from
#   /etc/fonts/conf.d/ (makes them the fallback for icon code points)
#   /usr/share/licenses/nerd-fonts/LICENSE
#
# Renovate updates the version and sha256 together (.github/renovate.json5,
# regex manager for build/zest/*.sh). Checked in build/zest/99-checks.sh.
###############################################################################

# renovate: datasource=github-release-attachments depName=ryanoasis/nerd-fonts
NERD_FONTS_VERSION=v3.5.1
NERD_FONTS_SHA256=01172f37db8543edb102e5cb5c64101c9f4686630804d49b419aa07b23a69996

work="$(mktemp -d)"
curl -fsSL --retry 3 -o "$work/symbols.tar.xz" \
    "https://github.com/ryanoasis/nerd-fonts/releases/download/${NERD_FONTS_VERSION}/NerdFontsSymbolsOnly.tar.xz"
echo "${NERD_FONTS_SHA256}  $work/symbols.tar.xz" | sha256sum -c -
tar -xJf "$work/symbols.tar.xz" -C "$work"

install -Dm0644 -t /usr/share/fonts/nerd-fonts \
    "$work/SymbolsNerdFont-Regular.ttf" "$work/SymbolsNerdFontMono-Regular.ttf"
install -Dm0644 -t /usr/share/fontconfig/conf.avail "$work/10-nerd-font-symbols.conf"
ln -sf /usr/share/fontconfig/conf.avail/10-nerd-font-symbols.conf /etc/fonts/conf.d/
install -Dm0644 -t /usr/share/licenses/nerd-fonts "$work/LICENSE"
rm -rf "$work"

# Font packages refresh fontconfig's cache through an RPM trigger; do the same
fc-cache -f /usr/share/fonts/nerd-fonts

echo "Zest Nerd Font symbols complete!"
