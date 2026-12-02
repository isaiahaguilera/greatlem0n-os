#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest Cleanup
###############################################################################
# Runs after the shared scripts. Removes repo files that zest-only scripts
# left in place for the rest of the build (repos don't work at runtime in
# bootc images).
###############################################################################

rm -f /etc/yum.repos.d/negativo17-fedora-multimedia.repo

echo "Zest cleanup complete!"
