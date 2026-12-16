# System recipes for the zest command. build/02-system-config.sh builds
# every custom/zest/*.just file into /usr/bin/zest.

# Turn passwordless sudo on or off for your user (asks for your password)
[group('System')]
toggle-sudo:
    sudo /usr/bin/toggle-passwordless-sudo

# bios: copied from Bluefin's `bios` recipe (ublue-os/bluefin system.just,
# 4ce84d0) without gum, which zest doesn't ship. Asks first, because the
# reboot is immediate. Over RDP or SSH, polkit asks for the password every
# time (system_files/usr/share/polkit-1/rules.d/40-greatlem0n-remote-desktop.rules).
#
# Reboot into this PC's firmware (UEFI) setup screen
[group('System')]
bios:
    #!/usr/bin/bash
    set -euo pipefail
    if [[ ! -d /sys/firmware/efi ]]; then
        echo "This PC boots in legacy BIOS mode, so rebooting into its setup from here isn't supported."
        echo "Press its setup key (often F2, F10, F12 or Del) while it starts instead."
        exit 1
    fi
    read -r -p "Reboot into the firmware setup now? [y/N] " answer
    if [[ "$answer" == [yY] ]]; then
        systemctl reboot --firmware-setup
    fi

# toggle-fish: the switch for /etc/profile.d/zz-greatlem0n-fish.sh, which
# swaps an interactive bash for fish. The file it reads is per user, so no
# sudo. Takes effect in the next terminal.
#
# Turn the automatic switch to fish in new terminals off or on (for your user)
[group('System')]
toggle-fish:
    #!/usr/bin/bash
    set -euo pipefail
    marker="${XDG_CONFIG_HOME:-$HOME/.config}/greatlem0n-os/no-auto-fish"
    if [[ -e "$marker" ]]; then
        rm -f "$marker"
        echo "New terminals start fish again."
    else
        mkdir -p "$(dirname "$marker")"
        touch "$marker"
        echo "New terminals stay in bash. Run 'zest toggle-fish' again to switch back."
    fi
