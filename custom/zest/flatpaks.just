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
    else
        # Link each list, so the image's version is the one in effect after every update
        sudo mkdir -p "$active"
        for list in "$lists"/*.preinstall; do
            sudo ln -sfn "$list" "$active/$(basename "$list")"
        done
        echo "Flatpak syncing is on: every boot now installs what the image's lists add and removes what they drop."
    fi
    sudo flatpak preinstall -y
