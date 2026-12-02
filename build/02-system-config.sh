#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# System Configuration Script
###############################################################################
# This script follows the @ublue-os/bluefin pattern for build scripts.
# It uses set -eoux pipefail for strict error handling and debugging.
###############################################################################

# Source helper functions
# shellcheck source=/dev/null
source /ctx/build/copr-helpers.sh

###############################################################################
# Copy System Files
###############################################################################
echo "::group:: Copy System Files"

# Copy system files structure to root (polkit, udev, etc.)
if [ -d /ctx/system_files/shared ]; then
    cp -r /ctx/system_files/shared/* /
fi

echo "::endgroup::"

###############################################################################
# Copy Custom Files
###############################################################################
echo "::group:: Copy Custom Files"

# Copy Flatpak preinstall files
mkdir -p /etc/flatpak/preinstall.d/
cp /ctx/custom/flatpaks/*.preinstall /etc/flatpak/preinstall.d/

echo "::endgroup::"

###############################################################################
# Build the zest Command
###############################################################################
# /usr/bin/zest is an executable justfile: a fixed header plus every
# custom/zest/*.just in name order. `zest` lists the recipes, `zest <recipe>`
# runs one from any folder. Parsing it here fails the build on a syntax error
# or a recipe name used twice.
echo "::group:: Build the zest Command"

{
    cat <<'EOF'
#!/usr/bin/env -S just --working-directory . --justfile
# zest: greatlem0n-os system recipes, run with plain just.
# Generated at build time from custom/zest/*.just in the greatlem0n-os repo.
# Edit those files, not this one.
#
# Rules: only recipes the maintainer actually uses, and only ones that depend
# on the image (its packages, services or config). No examples.

# List the recipes
[private]
default:
    @just --justfile {{ justfile() }} --list --list-heading $'zest commands:\n'
EOF
    for file in /ctx/custom/zest/*.just; do
        printf '\n# --- %s ---\n\n' "$(basename "$file")"
        cat "$file"
    done
} > /usr/bin/zest
chmod 0755 /usr/bin/zest
just --justfile /usr/bin/zest --summary

echo "::endgroup::"

###############################################################################
# System Configuration
###############################################################################
echo "::group:: System Configuration"

# Enable/disable systemd services
systemctl enable podman.socket
# Example: systemctl mask unwanted-service

# Enable SSH service
systemctl enable sshd.service

echo "::endgroup::"

echo "System Configuration Script complete!"
