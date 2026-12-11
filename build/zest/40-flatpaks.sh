#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest Flatpaks: Bazaar, Extension Manager, Mission Center and Brave Always, the Rest When Asked
###############################################################################
# A fresh zest install gets only Bazaar (the app store), Extension Manager
# (for the GNOME extensions the image ships), Mission Center (the system
# monitor that Ctrl+Shift+Esc opens; added 2026-12-07) and Brave (the web
# browser; added 2026-12-08). The full app list
# installs when the user runs `zest install-flatpaks` (maintainer's choice
# 2026-12-02, so a bare-bones install stays possible).
#
# How the pieces fit:
#   - flatpak-preinstall.service (system_files/zest/usr/lib/systemd/system/,
#     enabled below) runs `flatpak preinstall -y` at
#     every boot. It installs what the two folders flatpak reads list, and
#     removes apps it installed that are no longer listed.
#   - Bazaar, Extension Manager, Mission Center and Brave are always listed,
#     in system_files/zest/usr/share/flatpak/preinstall.d/: bazaar.preinstall
#     (the same path Bluefin uses), extension-manager.preinstall,
#     mission-center.preinstall and brave.preinstall.
#   - The full list, custom/flatpaks/*.preinstall in the repo, is copied below
#     to /usr/lib/greatlem0n-os/flatpaks/, where flatpak doesn't look.
#   - `zest install-flatpaks` (custom/zest/flatpaks.just) creates the marker
#     /etc/greatlem0n-os/flatpaks-on, links each list into
#     /etc/flatpak/preinstall.d/ and installs them right away.
#   - From then on, before every boot's `flatpak preinstall`,
#     /usr/libexec/greatlem0n-flatpak-links (system_files/zest) adds links
#     for lists the image gained and removes links to lists it dropped or
#     renamed. The links point into the image, so each image update's lists
#     are what gets synced. Marker and links live in /etc and survive image
#     updates (one link per file: a link for the whole folder blocks updates).
#
# The :stable (Bluefin) image doesn't run this script: it copies the list
# straight to /etc/flatpak/preinstall.d/ (build/bluefin/10-bluefin-only.sh).
###############################################################################

# system_files/zest ships flatpak-add-flathub-repos.service, which replaces
# Fedora's flatpak-add-fedora-repos.service (the Flathub remote file itself is
# downloaded in build/zest/10-foundation.sh)
systemctl enable flatpak-add-flathub-repos.service
systemctl disable flatpak-add-fedora-repos.service

# Install the listed Flatpaks at every boot: Bazaar, Extension Manager,
# Mission Center and Brave always, the full list once `zest install-flatpaks` turns it on (the unit is
# in system_files/zest because Fedora has none)
systemctl enable flatpak-preinstall.service

# FlatPark in Bazaar (the remote file is downloaded in
# build/zest/10-foundation.sh; both units are in system_files/zest, copied
# from Bluefin): the path unit copies the filter where sandboxed Bazaar can
# read it, and the timer saves the remote's setup as root after each boot,
# which Bazaar can't do from its sandbox
systemctl enable flatpark-filter-copy.path flatpark-metadata-sync.timer

mkdir -p /usr/lib/greatlem0n-os/flatpaks
cp /ctx/custom/flatpaks/*.preinstall /usr/lib/greatlem0n-os/flatpaks/

echo "Zest Flatpaks complete!"
