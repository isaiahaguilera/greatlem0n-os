#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest Foundation: negativo17 Codecs and Flathub
###############################################################################
# Copies what ublue-os/main (build_files/install.sh, packages.json) does on
# top of vanilla Silverblue, read 2026-12-01:
#   - negativo17 fedora-multimedia repo at priority 90, Mesa/VA-API/Intel media
#     swapped for negativo17's builds (H.264/HEVC hardware video), full ffmpeg
#   - Fedora's filtered Flathub remote and third-party repo tool removed,
#     the full Flathub remote added on first boot
#   - gnome-software-rpm-ostree removed (OS updates go through bootc only)
#
# Not from ublue-os/main: GNOME Software is removed too. Bazaar, a Flatpak
# that always installs at boot (system_files/zest/usr/share/flatpak/
# preinstall.d/bazaar.preinstall), is the app store instead (maintainer's
# choice 2026-12-02, for its speed; Bluefin does the same).
#
# The repo file stays for the rest of the build, so every later install
# prefers negativo17. build/zest/90-cleanup.sh removes it.
###############################################################################

###############################################################################
# negativo17 Multimedia Repository
###############################################################################
echo "::group:: negativo17 Multimedia Repository"

curl -fsSL --retry 3 https://negativo17.org/repos/fedora-multimedia.repo \
    -o /etc/yum.repos.d/negativo17-fedora-multimedia.repo

# Higher priority (lower number) than Fedora's default of 99
sed -i '/^\[fedora-multimedia\]$/a priority=90' /etc/yum.repos.d/negativo17-fedora-multimedia.repo

echo "::endgroup::"

###############################################################################
# Codecs
###############################################################################
echo "::group:: Codecs"

# Replace Fedora's Mesa, VA-API and Intel media stack with negativo17's builds
OVERRIDES=(
    intel-gmmlib
    intel-mediasdk
    intel-vpl-gpu-rt
    libheif
    libva
    libva-intel-media-driver
    mesa-dri-drivers
    mesa-filesystem
    mesa-libEGL
    mesa-libGL
    mesa-libgbm
    mesa-va-drivers
    mesa-vulkan-drivers
)
dnf5 -y distro-sync --skip-unavailable --repo=fedora-multimedia "${OVERRIDES[@]}"

# Full ffmpeg and codec libraries (replace Fedora's ffmpeg-free)
CODEC_PACKAGES=(
    ffmpeg
    ffmpeg-libs
    libavcodec
    libfdk-aac
    fdk-aac
    ffmpegthumbnailer
    heif-pixbuf-loader
    libheif
    libva-utils
    pipewire-libs-extra
)
dnf5 -y install --allowerasing "${CODEC_PACKAGES[@]}"

echo "::endgroup::"

###############################################################################
# Flathub
###############################################################################
echo "::group:: Flathub"

dnf5 -y remove fedora-flathub-remote fedora-third-party gnome-software-rpm-ostree
dnf5 -y remove gnome-software

mkdir -p /etc/flatpak/remotes.d/
curl -fsSL --retry 3 https://dl.flathub.org/repo/flathub.flatpakrepo \
    -o /etc/flatpak/remotes.d/flathub.flatpakrepo

# system_files/zest ships flatpak-add-flathub-repos.service, which replaces
# Fedora's flatpak-add-fedora-repos.service
systemctl enable flatpak-add-flathub-repos.service
systemctl disable flatpak-add-fedora-repos.service

# Install the listed Flatpaks at every boot: Bazaar and Extension Manager
# always, the full list once
# `zest install-flatpaks` turns it on (build/zest/40-flatpaks.sh; the unit is
# in system_files/zest because Fedora has none)
systemctl enable flatpak-preinstall.service

echo "::endgroup::"

echo "Zest foundation complete!"
