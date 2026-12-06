#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest Hidden Menu Entries
###############################################################################
# htop and nvtop run in a terminal, so their entries stay out of the app grid
# (kept from Bluefin, docs/bluefin-inventory.md section 5, "Hidden menu
# entries"). Edits the packages' files in /usr/share/applications/ (htop and
# nvtop from build/zest/20-tools.sh). Checked in build/zest/99-checks.sh.
###############################################################################

for entry in htop nvtop; do
    desktop-file-edit --set-key=NoDisplay --set-value=true "/usr/share/applications/$entry.desktop"
done

echo "Zest hidden entries complete!"
