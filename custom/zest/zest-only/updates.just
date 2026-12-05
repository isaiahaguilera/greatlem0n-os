# Update recipes for the zest command, :zest image only.
# build/zest/45-zest-recipes.sh appends every custom/zest/zest-only/*.just to
# /usr/bin/zest after build/02-system-config.sh has written it. The :stable
# image never reads this folder: it has uupd, not these timers.
#
# The timers: greatlem0n-update-*.timer in system_files/zest/usr/lib/systemd/system/
# (4 am daily, skipped on battery, never a reboot).

# System Flatpaks go through sudo: polkit only lets a local session update
# them without a password, and SSH and RDP sessions aren't local. Then the
# user's own Flatpaks, if any.
#
# Download updates now: stage the next system image and update Flatpaks (no reboot)
[group('Updates')]
update:
    sudo bootc upgrade
    sudo flatpak update --system --noninteractive -y
    flatpak update --user --noninteractive -y

# Turn the 4 am automatic updates off, or back on
[group('Updates')]
toggle-updates:
    #!/usr/bin/bash
    set -euo pipefail
    mapfile -t timers < <(systemctl list-unit-files 'greatlem0n-update-*.timer' --no-legend | awk '{print $1}')
    if systemctl is-enabled --quiet greatlem0n-update-system.timer; then
        sudo systemctl disable --now "${timers[@]}"
        echo "Automatic updates are off. 'zest toggle-updates' turns them back on."
    else
        sudo systemctl enable --now "${timers[@]}"
        echo "Automatic updates are on (4 am daily)."
    fi
