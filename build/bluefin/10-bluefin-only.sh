#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Bluefin-only Configuration Script
###############################################################################
# Runs only in the Bluefin-based :stable build (build/build.sh), never in the
# zest build. Holds what exists only because the base is Bluefin: overrides of
# Bluefin's fastfetch, the Flatpak lists in /etc (always installed), the
# Homebrew path under /usr/share/ublue-os,
# and the RDP polkit/udev rules parked until the zest RDP test.
#
# Delete this script and system_files/bluefin/ when :zest becomes official.
# See docs/silverblue-migration-plan.md.
###############################################################################

###############################################################################
# Copy Bluefin-only System Files
###############################################################################
echo "::group:: Copy Bluefin-only System Files"

if [ -d /ctx/system_files/bluefin ]; then
    cp -r /ctx/system_files/bluefin/* /
fi

echo "::endgroup::"

###############################################################################
# Copy Flatpak Preinstall Lists
###############################################################################
# Bluefin's flatpak-preinstall.service installs everything in these lists at
# every boot. The zest image places them elsewhere and installs them only on
# request (build/zest/40-flatpaks.sh).
echo "::group:: Copy Flatpak Preinstall Lists"

mkdir -p /etc/flatpak/preinstall.d/
cp /ctx/custom/flatpaks/*.preinstall /etc/flatpak/preinstall.d/

echo "::endgroup::"

###############################################################################
# Copy Brewfiles (Homebrew path)
###############################################################################
echo "::group:: Copy Brewfiles"

# Copy Brewfiles to standard location
mkdir -p /usr/share/ublue-os/homebrew/
cp /ctx/custom/brew/*.Brewfile /usr/share/ublue-os/homebrew/

echo "::endgroup::"

echo "Bluefin-only Configuration Script complete!"
