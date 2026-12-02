#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest Tools Kept from Bluefin
###############################################################################
# Fedora packages the maintainer chose to keep from Bluefin:
#   - distrobox: container-based dev boxes
#   - just: plain just instead of ujust
#   - smartmontools: drive health monitoring (smartd) for the data SSD
#   - fastfetch: default config, no wrapper or aliases
###############################################################################

dnf5 -y install distrobox just smartmontools fastfetch

systemctl enable smartd.service

echo "Zest tools complete!"
