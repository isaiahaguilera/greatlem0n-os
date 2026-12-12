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

# sed adds nothing, without an error, if negativo17 renames the section. The
# build would then quietly take Fedora's versions of some codec packages, so
# stop it here instead
if ! grep -qx 'priority=90' /etc/yum.repos.d/negativo17-fedora-multimedia.repo; then
    echo "negativo17's repo file has no [fedora-multimedia] section; the priority line didn't go in" >&2
    exit 1
fi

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
    # Hardware video for Intel GPUs from before about 2015 (newer ones use
    # libva-intel-media-driver above); kept "for now" (inventory section 1)
    intel-vaapi-driver
)
dnf5 -y install --allowerasing "${CODEC_PACKAGES[@]}"

echo "::endgroup::"

###############################################################################
# Flathub
###############################################################################
echo "::group:: Flathub"

dnf5 -y remove fedora-flathub-remote fedora-third-party gnome-software-rpm-ostree gnome-software

mkdir -p /etc/flatpak/remotes.d/
curl -fsSL --retry 3 https://dl.flathub.org/repo/flathub.flatpakrepo \
    -o /etc/flatpak/remotes.d/flathub.flatpakrepo

# The Flathub and preinstall services are enabled in build/zest/40-flatpaks.sh
# (config phase): their unit files come from system_files/zest/

echo "::endgroup::"

###############################################################################
# FlatPark (a second app store in Bazaar, next to Flathub; decided 2026-12-10)
###############################################################################
# Bluefin's setup (ublue-os/bluefin #5164), at Bluefin's path so a PC switching
# from Bluefin keeps its FlatPark remote working. flatpak adds remotes from
# /usr/share/flatpak/remotes.d/ on its own. The file comes from FlatPark at
# build time, so it has every key FlatPark signs with (Bluefin's copy lacks
# the 2026-11 one), plus Bluefin's line that keeps apps Flathub also has
# coming from Flathub (the list: system_files/zest/usr/share/flatpak/flatpark.filter).
# The two services that make it show in sandboxed Bazaar are enabled in
# build/zest/40-flatpaks.sh.
echo "::group:: FlatPark"

mkdir -p /usr/share/flatpak/remotes.d/
curl -fsSL --retry 3 https://dl.flatpark.org/flatpark.flatpakrepo \
    -o /usr/share/flatpak/remotes.d/flatpark.flatpakrepo
sed -i -e '/^Filter=/d' \
    -e '/^\[Flatpak Repo\]/a Filter=/usr/share/flatpak/flatpark.filter' \
    /usr/share/flatpak/remotes.d/flatpark.flatpakrepo

echo "::endgroup::"

echo "Zest foundation complete!"
