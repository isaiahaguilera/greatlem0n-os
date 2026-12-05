# Update recipes for the zest command, :zest image only.
# build/zest/45-zest-recipes.sh appends every custom/zest/zest-only/*.just to
# /usr/bin/zest after build/02-system-config.sh has written it. The :stable
# image never reads this folder: it has uupd, not these timers.
#
# The timers: greatlem0n-update-*.timer in system_files/zest/usr/lib/systemd/system/
# (4 am daily, skipped on battery, never a reboot).

# System Flatpaks go through sudo: polkit only lets a local session update
# them without a password, and SSH and RDP sessions aren't local. Then the
# user's own Flatpaks, if any. Then Homebrew, but only as the user who owns
# it (UID 1000, from brew-setup.service): brew refuses to run as root, and
# another user can't write to it.
#
# Download updates now: stage the next system image, update Flatpaks and Homebrew (no reboot)
[group('Updates')]
update:
    #!/usr/bin/bash
    set -euo pipefail
    sudo bootc upgrade
    sudo flatpak update --system --noninteractive -y
    flatpak update --user --noninteractive -y
    brew=/home/linuxbrew/.linuxbrew/bin/brew
    if [[ -x "$brew" ]]; then
        if [[ "$(stat -L -c %u "$brew")" == "$(id -u)" ]]; then
            "$brew" update && "$brew" upgrade
        else
            echo "Homebrew: skipped (owned by another user)"
        fi
    fi

# Off also leaves /etc/greatlem0n-os/updates-off, which every
# greatlem0n-update-*.service checks: an update timer that a later image adds
# then stays quiet too.
#
# Turn the 4 am automatic updates off, or back on
[group('Updates')]
toggle-updates:
    #!/usr/bin/bash
    set -euo pipefail
    mapfile -t timers < <(systemctl list-unit-files 'greatlem0n-update-*.timer' --no-legend | awk '{print $1}')
    marker=/etc/greatlem0n-os/updates-off
    if systemctl is-enabled --quiet greatlem0n-update-system.timer; then
        sudo systemctl disable --now "${timers[@]}"
        sudo install -D -m 0644 /dev/null "$marker"
        echo "Automatic updates are off. 'zest toggle-updates' turns them back on."
    else
        sudo rm -f "$marker"
        sudo systemctl enable --now "${timers[@]}"
        echo "Automatic updates are on (4 am daily)."
    fi
