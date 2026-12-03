#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest Build Script Runner
###############################################################################
# Runs the :zest build (Containerfile.zest) in this order:
#   1. copy system_files/zest/ onto /
#   2. zest-only scripts build/zest/[1-8]*.sh, in numeric order
#   3. shared scripts 02 04 11 12 13 (not 03: zest ships its own policy.json)
#   4. zest-only scripts build/zest/9[0-8]*.sh (cleanup)
#   5. build/zest/99-checks.sh, which fails the build if a check fails
###############################################################################

echo "Starting zest build process..."

###############################################################################
# 1. Zest-only system files
###############################################################################
if [ -d /ctx/system_files/zest ]; then
    cp -r /ctx/system_files/zest/* /
fi

###############################################################################
# 2. Zest-only setup scripts (what ublue-os/main used to provide)
###############################################################################
for script in /ctx/build/zest/[1-8]*.sh; do
    [ -e "$script" ] || continue
    "$script"
done

###############################################################################
# 3. Shared scripts (also used by the Bluefin-based :stable build)
###############################################################################
# System configuration - copy system_files/shared, build /usr/bin/zest, services
/ctx/build/02-system-config.sh

# Not 03-patch-containers-policy.sh: zest ships system_files/zest/etc/containers/policy.json

# Package installation and removal
/ctx/build/04-packages.sh

# VSCode from the Microsoft repo
/ctx/build/11-vscode.sh

# cloudflared from the Cloudflare repo
/ctx/build/12-cloudflared.sh

# Claude Desktop from the claude-desktop-debian repo
/ctx/build/13-claude-desktop.sh

###############################################################################
# 4. Zest-only cleanup scripts
###############################################################################
for script in /ctx/build/zest/9[0-8]*.sh; do
    [ -e "$script" ] || continue
    "$script"
done

###############################################################################
# 5. Self-checks (fail the build if anything promised is missing)
###############################################################################
/ctx/build/zest/99-checks.sh

echo ""
echo "================================================"
echo "Zest build process completed successfully!"
echo "================================================"
