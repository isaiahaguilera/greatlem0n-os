#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest Kept Packages
###############################################################################
# Fedora packages zest keeps from Bluefin, plus greatlem0n-os's own additions,
# one array per row of docs/bluefin-inventory.md section 3 (decided
# 2026-12-03). Anything dropped there is a one-line add here later.
# Checked in build/zest/99-checks.sh ("kept packages").
###############################################################################

# Milestone 1 tools: dev boxes, the zest command runner, drive health (smartd)
# and fastfetch with its default config
TOOLS=(distrobox just smartmontools fastfetch)

# Hardware and peripherals: troubleshooting only (lm_sensors.service is turned
# off in build/zest/60-services.sh; the sensors command stays)
HARDWARE=(lm_sensors lshw evtest powertop nvtop)

# Security keys and smart cards: YubiKey support for later
SECURITY_KEYS=(pam_yubico pamu2fcfg yubikey-manager openssh-askpass)

# Network troubleshooting
NETWORK=(tcpdump traceroute net-tools)

# Developer and command-line tools (gcc-c++ with python3-devel below builds
# Python packages that have no prebuilt wheels inside venvs)
DEVELOPER=(gcc-c++ setools-console htop vim-enhanced)

# Desktop helpers: dialogs, the adw-gtk3 theme for GTK3 apps, Qt window
# decorations, tray icon libraries, Flatpak helpers
DESKTOP=(
    zenity
    adw-gtk3-theme
    qadwaitadecorations-qt5
    libappindicator-gtk3
    libayatana-appindicator-gtk3
    xdg-native-messaging-proxy
    xdg-terminal-exec
    flatpak-spawn
)

# Fonts (the Nerd Font symbols come from build/zest/22-nerd-font-symbols.sh)
FONTS=(jetbrains-mono-fonts-all)

# Compatibility and small tools
COMPAT=(libxcrypt-compat lsb_release dbus-tools)

# greatlem0n-os's own: daily shell tools from Fedora instead of Homebrew, and
# a troubleshooting and Python build kit (iotop-c is Fedora's iotop: the C
# rewrite, same iotop command)
OURS=(eza fzf zoxide gh ShellCheck strace iotop-c python3-devel)

dnf5 -y install "${TOOLS[@]}" "${HARDWARE[@]}" "${SECURITY_KEYS[@]}" \
    "${NETWORK[@]}" "${DEVELOPER[@]}" "${DESKTOP[@]}" "${FONTS[@]}" \
    "${COMPAT[@]}" "${OURS[@]}"

# vim is the default editor for every shell (the two packages conflict)
dnf5 -y swap nano-default-editor vim-default-editor

# Mission Center (a Flatpak) replaces System Monitor; yelp stays for Help
dnf5 -y remove gnome-system-monitor

systemctl enable smartd.service

echo "Zest kept packages complete!"
