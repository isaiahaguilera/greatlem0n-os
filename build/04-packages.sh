#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Packages Install Script
###############################################################################
# This script follows the @ublue-os/bluefin pattern for build scripts.
# It uses set -eoux pipefail for strict error handling and debugging.
###############################################################################

# Source helper functions
# shellcheck source=/dev/null
source /ctx/build/copr-helpers.sh

###############################################################################
# Install Packages
###############################################################################
echo "::group:: Install Packages"

# Install packages using dnf5
# Example: dnf5 install -y tmux

FEDORA_PACKAGES=(
    zsh
    fish
    tmux
    keychain
    git
    stow
    rclone
    fail2ban
    gparted
    # Virtual machines (libvirt + QEMU/KVM), managed with virsh/virt-install
    libvirt-daemon-kvm
    libvirt-daemon-config-network
    qemu-kvm
    virt-install
)

dnf5 install -y "${FEDORA_PACKAGES[@]}"

###############################################################################
# Install Packages from COPR Repositories
###############################################################################

# Install ghostty from scottames/ghostty COPR
copr_install_isolated "scottames/ghostty" ghostty

# Example using COPR with isolated pattern:
# copr_install_isolated "ublue-os/staging" package-name

echo "::endgroup::"

###############################################################################
# Remove Packages
###############################################################################
echo "::group:: Remove Packages"

# Remove packages that come with the base image
# Example: dnf5 remove -y firefox

# Firefox (the Flatpak replaces it). dnf5 says "Nothing to do" and exits 0
# when they aren't installed, so this works on any base image
dnf5 -y remove firefox firefox-langpacks

echo "::endgroup::"
echo "Packages Install Script complete!"
