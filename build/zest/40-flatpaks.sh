#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest Flatpaks: Bazaar and Extension Manager Always, the Rest When Asked
###############################################################################
# A fresh zest install gets only Bazaar (the app store) and Extension Manager
# (for the GNOME extensions the image ships). The full app list
# installs when the user runs `zest install-flatpaks` (maintainer's choice
# 2026-12-02, so a bare-bones install stays possible).
#
# How the pieces fit:
#   - flatpak-preinstall.service (system_files/zest/usr/lib/systemd/system/,
#     enabled in build/zest/10-foundation.sh) runs `flatpak preinstall -y` at
#     every boot. It installs what the two folders flatpak reads list, and
#     removes apps it installed that are no longer listed.
#   - Bazaar and Extension Manager are always listed, in
#     system_files/zest/usr/share/flatpak/preinstall.d/: bazaar.preinstall
#     (the same path Bluefin uses) and extension-manager.preinstall.
#   - The full list, custom/flatpaks/*.preinstall in the repo, is copied below
#     to /usr/lib/greatlem0n-os/flatpaks/, where flatpak doesn't look.
#   - `zest install-flatpaks` (custom/zest/flatpaks.just) replaces the empty
#     /etc/flatpak/preinstall.d/ with a link to that folder and installs the
#     lists right away. The link points into the image, so from then on every
#     image update's lists (new, renamed or dropped ones too) are synced at
#     boot. The link lives in /etc, so it survives image updates.
#
# The :stable (Bluefin) image doesn't run this script: it copies the list
# straight to /etc/flatpak/preinstall.d/ (build/bluefin/10-bluefin-only.sh).
###############################################################################

mkdir -p /usr/lib/greatlem0n-os/flatpaks
cp /ctx/custom/flatpaks/*.preinstall /usr/lib/greatlem0n-os/flatpaks/

echo "Zest Flatpaks complete!"
