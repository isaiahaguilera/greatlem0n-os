# Flatpak recipes for the zest command. build/02-system-config.sh builds
# every custom/zest/*.just file into /usr/bin/zest.

# Install the image's Flatpak apps now, and keep them in sync with the image at every boot
[group('Apps')]
install-flatpaks:
    #!/usr/bin/bash
    set -euo pipefail
    # The full app lists in the zest image (custom/flatpaks/*.preinstall in
    # the repo, copied there by build/zest/40-flatpaks.sh)
    lists=/usr/lib/greatlem0n-os/flatpaks
    # flatpak-preinstall.service reads this folder at every boot
    active=/etc/flatpak/preinstall.d
    if [[ ! -d "$lists" ]]; then
        # The :stable (Bluefin) image already has the lists in /etc and syncs them at boot
        echo "This image installs its Flatpaks at boot already. Syncing now."
    elif [[ "$(readlink "$active" || true)" == "$lists" ]]; then
        echo "Flatpak syncing is already on. Syncing now."
    else
        # Swap the whole folder for a link to the image's lists, so lists the
        # image adds, renames or drops later are followed without running this
        # again. The image ships the folder empty; links an earlier version of
        # this recipe made (one per list) are replaced too. Anything else in
        # it is the user's own, so stop rather than delete it.
        if [[ -e "$active" || -L "$active" ]]; then
            if [[ ! -d "$active" || -L "$active" ]]; then
                echo "$active isn't a folder; move it away and run this again." >&2
                exit 1
            fi
            own=$(find "$active" -mindepth 1 ! \( -type l -lname "$lists/*" \) -print)
            if [[ -n "$own" ]]; then
                echo "$active holds files of your own:" >&2
                echo "$own" >&2
                echo "Move them away and run this again." >&2
                exit 1
            fi
            sudo rm -rf "$active"
        fi
        sudo ln -s "$lists" "$active"
        echo "Flatpak syncing is on: every boot now installs what the image's lists add and removes what they drop."
    fi
    sudo flatpak preinstall -y
