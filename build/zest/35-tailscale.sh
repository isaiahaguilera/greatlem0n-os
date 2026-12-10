#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Tailscale from Tailscale's Repository
###############################################################################
# Kept from Bluefin (inventory section 2; requirement 2026-12-01). Fedora's
# own tailscale package lags well behind (1.102 against 1.106 here on
# 2026-12-10), so the package comes from Tailscale's own stable repo, whose file is removed after install (repos don't work at runtime in
# bootc images). Its signing key stays in the RPM database (allowed in
# build/zest/99-checks.sh, require_only_keys).
#
# tailscaled.service is enabled here (the unit comes with the package). The
# user becomes Tailscale's operator, so `tailscale` works without sudo, through
# greatlem0n-tailscale-operator.service (system_files/zest/, enabled in
# build/zest/60-services.sh). Log in once with `sudo tailscale up`.
# `zest tailscale-exit-node` (custom/zest/tailscale.just) uses it.
###############################################################################

curl -fsSL --retry 3 https://pkgs.tailscale.com/stable/fedora/tailscale.repo \
    -o /etc/yum.repos.d/tailscale.repo

dnf5 -y install tailscale

# Clean up repo file (required - repos don't work at runtime in bootc images)
rm -f /etc/yum.repos.d/tailscale.repo

systemctl enable tailscaled.service

echo "Tailscale installed successfully"
