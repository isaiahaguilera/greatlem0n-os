#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest Build Script Runner
###############################################################################
# Runs one phase of the :zest build. Containerfile.zest calls it once per
# phase, each in its own RUN step, so a change to config files reuses the
# cached package step instead of downloading every package again.
#
#   packages: zest-only package scripts build/zest/[1-3]*.sh, then the shared
#             scripts 04 11 12 13, then build/zest/90-cleanup.sh
#             (removes repo files and build leftovers)
#   config:   copy system_files/zest/ onto /, the shared 02 (system_files/
#             shared, /usr/bin/zest, base services), then zest-only config
#             scripts build/zest/[4-8]*.sh (config files, services, recipes)
#   check:    build/zest/99-checks.sh, which fails the build if a check fails
#
# Numbering rule for build/zest/: 1x-3x install packages, 4x-8x place config
# and enable services, 90 cleans up after the packages, 99 checks.
###############################################################################

phase="${1:-}"

case "$phase" in
packages)
    echo "Zest build: packages"

    # Zest-only package scripts (what ublue-os/main used to provide)
    for script in /ctx/build/zest/[1-3]*.sh; do
        [ -e "$script" ] || continue
        "$script"
    done

    # Shared scripts (also used by the Bluefin-based :stable build)
    # Package installation and removal
    /ctx/build/04-packages.sh
    # VSCode from the Microsoft repo
    /ctx/build/11-vscode.sh
    # cloudflared from the Cloudflare repo
    /ctx/build/12-cloudflared.sh
    # Claude Desktop from the claude-desktop-debian repo
    /ctx/build/13-claude-desktop.sh

    # Remove repo files and package-build leftovers
    /ctx/build/zest/90-cleanup.sh
    ;;
config)
    echo "Zest build: config"

    # Zest-only system files
    if [ -d /ctx/system_files/zest ]; then
        cp -R /ctx/system_files/zest/* /
    fi

    # Shared: copy system_files/shared, build /usr/bin/zest, base services
    # (not 03-patch-containers-policy.sh: zest ships its own policy.json)
    /ctx/build/02-system-config.sh

    # Zest-only config scripts
    for script in /ctx/build/zest/[4-8]*.sh; do
        [ -e "$script" ] || continue
        "$script"
    done

    # Compile the GNOME settings defaults last, so the overrides copied from
    # system_files/zest/usr/share/glib-2.0/schemas/ (zz0-greatlem0n-os.gschema.override:
    # extensions on by default) take effect
    glib-compile-schemas /usr/share/glib-2.0/schemas
    ;;
check)
    # Self-checks (fail the build if anything promised is missing)
    /ctx/build/zest/99-checks.sh
    ;;
*)
    echo "Usage: build.sh packages|config|check" >&2
    exit 2
    ;;
esac

echo "Zest build phase '$phase' completed successfully!"
