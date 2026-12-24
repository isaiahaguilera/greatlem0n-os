#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Build Script Runner
###############################################################################
# Runs one phase of the image build. The Containerfile calls it once per
# phase, each in its own RUN step, so a change to config files reuses the
# cached package step instead of downloading every package again.
#
#   packages: the package scripts (10-35), then 04 11 12 13 14, then
#             90-cleanup.sh (removes repo files and build leftovers)
#   config:   copy system_files/etc and system_files/usr onto /, then
#             02-system-config.sh (/usr/bin/zest, base services), then the
#             config scripts (40-60), then compile GNOME schemas and dconf
#   check:    99-checks.sh, which fails the build if a check fails
#
# Every script is listed by name below, in the order it runs. A glob such as
# [1-3]*.sh would also pick up 11-14 and change the order.
#
# Numbering rule: 0x and 1x-3x install packages (0x and 11-13 came from the
# old shared build), 4x-8x place config and enable services, 90 cleans up
# after the packages, 99 checks.
###############################################################################

phase="${1:-}"

case "$phase" in
packages)
    echo "Build: packages"

    # Base packages and repos (what ublue-os/main used to provide), tools,
    # fonts, the prompt, GNOME extensions, Tailscale
    /ctx/build/10-foundation.sh
    /ctx/build/20-tools.sh
    /ctx/build/22-nerd-font-symbols.sh
    /ctx/build/24-starship.sh
    /ctx/build/30-gnome-extensions.sh
    /ctx/build/35-tailscale.sh

    # Package installation and removal
    /ctx/build/04-packages.sh
    # VSCode from the Microsoft repo
    /ctx/build/11-vscode.sh
    # cloudflared from the Cloudflare repo
    /ctx/build/12-cloudflared.sh
    # Claude Desktop from the claude-desktop-debian repo
    /ctx/build/13-claude-desktop.sh
    # Proton Mail Bridge and Lumo, pinned RPMs with Proton's signatures checked
    /ctx/build/14-proton.sh

    # Remove repo files and package-build leftovers
    /ctx/build/90-cleanup.sh
    ;;
config)
    echo "Build: config"

    # System files. First, refuse to overwrite anything the image already has
    # (from Fedora's base or a package) unless it's listed below on purpose:
    # otherwise a file Fedora starts shipping, such as one we copied from
    # upstream, would be replaced without anyone noticing (Fedora's base
    # ships some files without a package, so rpm can't tell).
    # Only etc/ and usr/ are copied: system_files/README.md stays in the repo.
    # (none today: Fedora 45 ships no /etc/containers/policy.json, so our own
    # one adds a file rather than replacing one)
    intended_overrides=(
    )
    collisions=()
    for root in etc usr; do
        while IFS= read -r -d '' file; do
            target="/${file#/ctx/system_files/}"
            [[ -e "$target" || -L "$target" ]] || continue
            [[ " ${intended_overrides[*]} " == *" $target "* ]] && continue
            collisions+=("$target")
        done < <(find "/ctx/system_files/$root" \( -type f -o -type l \) -print0)
    done
    if [[ "${#collisions[@]}" -gt 0 ]]; then
        echo "::error:: system_files would overwrite files the image already has:" >&2
        printf '  - %s\n' "${collisions[@]}" >&2
        echo "Drop our copy if Fedora now ships it, or list it in intended_overrides." >&2
        exit 1
    fi
    cp -R /ctx/system_files/etc /ctx/system_files/usr /

    # /usr/bin/zest from custom/zest/*.just, base services (sshd, podman.socket)
    /ctx/build/02-system-config.sh

    # Flatpak lists and services, hidden menu entries, services and timers
    /ctx/build/40-flatpaks.sh
    /ctx/build/50-hidden-entries.sh
    /ctx/build/60-services.sh

    # Compile the GNOME settings defaults last, so the overrides copied from
    # system_files/usr/share/glib-2.0/schemas/ (zz0-greatlem0n-os.gschema.override:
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
    /ctx/build/99-checks.sh
    ;;
*)
    echo "Usage: build.sh packages|config|check" >&2
    exit 2
    ;;
esac

echo "Build phase '$phase' completed successfully!"
