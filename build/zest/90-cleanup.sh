#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest Cleanup
###############################################################################
# Runs last in the packages phase (build/zest/build.sh), after the shared
# package scripts. Removes what installing packages leaves behind that must
# not ship, so `bootc container lint --fatal-warnings` (Containerfile.zest)
# passes:
#   - repo files zest-only scripts kept for the rest of the build, and COPR
#     repo files (repos don't work at runtime in bootc images)
#   - /run content: /run is a fresh tmpfs at every boot, so files packages
#     leave there are never seen (lint: nonempty-run-tmp)
#   - /var content without a tmpfiles.d entry (lint: var-tmpfiles): bootc only
#     copies the image's /var at first install, never on updates
###############################################################################

rm -f /etc/yum.repos.d/negativo17-fedora-multimedia.repo
# COPR repo files: copr_install_isolated (build/copr-helpers.sh) disables
# them after install but leaves the files (ghostty's today)
rm -f /etc/yum.repos.d/_copr:*

# /run: what packages' scriptlets left there. Named one by one, because
# Podman bind-mounts files inside /run (such as /run/systemd/resolve/) during
# the build, so clearing all of /run fails
rm -rf /run/dnf /run/fail2ban /run/gluster /run/selinux-policy

# /var: dnf's build state, and iscsi-initiator-utils' folders (it comes with
# libvirt; zest doesn't use iSCSI: if it ever does, ship a tmpfiles.d entry
# for /var/lib/iscsi instead). A new lint warning names the next path to
# handle.
rm -rf /var/lib/dnf /var/lib/rpm-state /var/lib/iscsi

echo "Zest cleanup complete!"
