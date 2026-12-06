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

    # Zest-only system files. First, refuse to overwrite anything the image
    # already has (from Fedora's base or a package) unless it's listed below
    # on purpose: otherwise a file Fedora starts shipping, such as one zest
    # copied from upstream, would be replaced without anyone noticing
    # (Fedora's base ships some files without a package, so rpm can't tell).
    # (none today: Fedora 45 ships no /etc/containers/policy.json, so zest's
    # own one adds a file rather than replacing one)
    intended_overrides=(
    )
    if [ -d /ctx/system_files/zest ]; then
        collisions=()
        while IFS= read -r -d '' file; do
            target="/${file#/ctx/system_files/zest/}"
            [[ -e "$target" || -L "$target" ]] || continue
            [[ " ${intended_overrides[*]} " == *" $target "* ]] && continue
            collisions+=("$target")
        done < <(find /ctx/system_files/zest \( -type f -o -type l \) -print0)
        if [[ "${#collisions[@]}" -gt 0 ]]; then
            echo "::error:: system_files/zest would overwrite files the image already has:" >&2
            printf '  - %s\n' "${collisions[@]}" >&2
            echo "Drop zest's copy if Fedora now ships it, or list it in intended_overrides." >&2
            exit 1
        fi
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
    # extensions and desktop defaults) take effect. --strict fails the build
    # on a mistyped key or value, which glib-compile-schemas otherwise skips.
    glib-compile-schemas --strict /usr/share/glib-2.0/schemas
    # Compile the dconf system databases, so the command shortcuts in
    # /etc/dconf/db/distro.d/50-greatlem0n-shortcuts and the login screen's
    # power setting in /etc/dconf/db/gdm.d/50-greatlem0n-power take effect
    dconf update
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
