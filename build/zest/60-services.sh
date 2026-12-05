#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest Services
###############################################################################
# Turns on the services zest adds in place of Bluefin's (inventory section 2).
# Runs in the config phase (build/zest/build.sh), so the unit files from
# system_files/zest/usr/lib/systemd/system/ are already in place. Each
# section names its unit files; 99-checks.sh checks each one is enabled.
###############################################################################

###############################################################################
# Updates
###############################################################################
# greatlem0n-update-system.timer stages the next image (never a reboot) and
# greatlem0n-update-flatpak.timer updates Flatpaks, both at 4 am. `zest update`
# and `zest toggle-updates` (custom/zest/zest-only/updates.just) run and
# switch them.
systemctl enable greatlem0n-update-system.timer greatlem0n-update-flatpak.timer

# Fedora's own updaters stay off: bootc-fetch-apply-updates.timer reboots by
# itself, and rpm-ostreed-automatic.timer would be a second updater. Both are
# off in Fedora's presets today; this keeps it that way if a preset changes.
systemctl disable bootc-fetch-apply-updates.timer rpm-ostreed-automatic.timer

echo "Zest services complete!"
