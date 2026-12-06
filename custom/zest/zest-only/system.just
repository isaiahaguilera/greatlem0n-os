# System recipes for the zest command, :zest image only.
# build/zest/45-zest-recipes.sh appends every custom/zest/zest-only/*.just to
# /usr/bin/zest after build/02-system-config.sh has written it.
#
# bios: copied from Bluefin's `bios` recipe (ublue-os/bluefin system.just,
# 4ce84d0) without gum, which zest doesn't ship. Asks first, because the
# reboot is immediate. Over RDP or SSH, polkit asks for the password every
# time (system_files/zest/usr/share/polkit-1/rules.d/40-greatlem0n-remote-desktop.rules).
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
