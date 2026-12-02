#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Bluefin-only Configuration Script
###############################################################################
# Runs only in the Bluefin-based :stable build (build/build.sh), never in the
# zest build. Holds what exists only because the base is Bluefin: overrides of
# Bluefin's fastfetch, the ujust and Homebrew paths under /usr/share/ublue-os,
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
# Copy Custom Files (ujust and Homebrew paths)
###############################################################################
echo "::group:: Copy Custom Files"

# Copy Brewfiles to standard location
mkdir -p /usr/share/ublue-os/homebrew/
cp /ctx/custom/brew/*.Brewfile /usr/share/ublue-os/homebrew/

# Consolidate Just Files
mkdir -p /usr/share/ublue-os/just/
find /ctx/custom/ujust -iname '*.just' -exec printf "\n\n" \; -exec cat {} \; >> /usr/share/ublue-os/just/60-custom.just

echo "::endgroup::"

echo "Bluefin-only Configuration Script complete!"
