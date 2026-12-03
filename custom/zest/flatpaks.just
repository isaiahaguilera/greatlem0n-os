# Flatpak recipes for the zest command. build/02-system-config.sh builds
# every custom/zest/*.just file into /usr/bin/zest.

# Install the image's Flatpak apps now, and keep them in sync with the image at every boot
[group('Apps')]
install-flatpaks:
    #!/usr/bin/bash
    set -euo pipefail
    # Turns syncing on for this machine. From then on, before every boot's
    # `flatpak preinstall`, /usr/libexec/greatlem0n-flatpak-links (in
    # system_files/zest) links the image's lists into /etc/flatpak/preinstall.d,
    # so apps added to a list install and apps dropped from it are removed.
    marker=/etc/greatlem0n-os/flatpaks-on
    if [[ ! -x /usr/libexec/greatlem0n-flatpak-links ]]; then
        # The :stable (Bluefin) image already has the lists in /etc and syncs them at boot
        echo "This image installs its Flatpaks at boot already. Syncing now."
    elif [[ -e "$marker" ]]; then
        echo "Flatpak syncing is already on. Syncing now."
        sudo /usr/libexec/greatlem0n-flatpak-links
    else
        sudo mkdir -p "$(dirname "$marker")"
        sudo touch "$marker"
        sudo /usr/libexec/greatlem0n-flatpak-links
        echo "Flatpak syncing is on: every boot now installs what the image's lists add and removes what they drop."
    fi
    sudo flatpak preinstall -y
