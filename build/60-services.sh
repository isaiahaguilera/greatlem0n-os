#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest Services
###############################################################################
# Turns on the services zest adds in place of Bluefin's (inventory section 2).
# Runs in the config phase (build/build.sh), so the unit files from
# system_files/usr/lib/systemd/system/ are already in place. Each
# section names its unit files; 99-checks.sh checks each one is enabled.
###############################################################################

###############################################################################
# Updates
###############################################################################
# greatlem0n-update-system.timer stages the next image (never a reboot),
# greatlem0n-update-flatpak.timer updates Flatpaks and
# greatlem0n-update-brew.timer updates Homebrew, all at 4 am. `zest update`
# and `zest toggle-updates` (custom/zest/updates.just) run and
# switch them.
systemctl enable greatlem0n-update-system.timer greatlem0n-update-flatpak.timer \
    greatlem0n-update-brew.timer

# Fedora's own updaters stay off: bootc-fetch-apply-updates.timer reboots by
# itself, and rpm-ostreed-automatic.timer would be a second updater. Both are
# off in Fedora's presets today; this keeps it that way if a preset changes.
systemctl disable bootc-fetch-apply-updates.timer rpm-ostreed-automatic.timer

# fwupd-refresh.timer (Fedora's, from fwupd) downloads the list of firmware
# updates from LVFS, about once a day (it wakes hourly; fwupd skips the
# download while its list is under a day old). Fedora leaves it off because
# GNOME Software normally does this, and zest has no GNOME Software (Bazaar
# instead), so before this nothing ever looked. It never installs anything:
# `fwupdmgr update` does, by hand. Each run also makes the fwupd daemon
# rewrite /run/motd.d/85-fwupd, which /usr/libexec/greatlem0n-update-check
# reads for its "firmware updates are available" line.
systemctl enable fwupd-refresh.timer

###############################################################################
# Homebrew
###############################################################################
# brew-setup.service (copied from ghcr.io/ublue-os/brew in Containerfile)
# unpacks /usr/share/homebrew.tar.zst into /home/linuxbrew at first boot
systemctl enable brew-setup.service

###############################################################################
# Recovery
###############################################################################
# After an update merges /etc, rebuild the crypto-policy files from the
# merged config (copied from ublue-os/main until Fedora's base image ships its
# own: system_files/usr/lib/systemd/system/bootc-update-crypto-policies.service).
# The CA trust store needs nothing here: the base image has done that itself
# since 45.20261205 (atomic-update-ca-trust.service), and a second copy races it.
# The emergency-shell generator needs no enabling: systemd runs everything in
# /usr/lib/systemd/system-generators/.
systemctl enable bootc-update-crypto-policies.service
# The same for the dconf system databases: rebuild them from their keyfiles,
# so zest's GNOME shortcuts (/etc/dconf/db/distro.d/50-greatlem0n-shortcuts)
# reach machines whose compiled copy changed, such as the PC's Bluefin one
# (system_files/usr/lib/systemd/system/greatlem0n-dconf-update.service)
systemctl enable greatlem0n-dconf-update.service

###############################################################################
# Sensors
###############################################################################
# Fedora's preset turns lm_sensors.service on with the lm_sensors package
# (build/20-tools.sh); zest keeps only the sensors command: the CPU
# sensor loads by itself (inventory section 2, Hardware sensors)
systemctl disable lm_sensors.service

###############################################################################
# GTK3 theme
###############################################################################
# GTK3 apps follow GNOME's dark mode: greatlem0n-gtk3-theme-sync.service
# (system_files/usr/lib/systemd/user/, copied from Bluefin) switches
# adw-gtk3 and adw-gtk3-dark, for every user
systemctl --global enable greatlem0n-gtk3-theme-sync.service

###############################################################################
# Tailscale
###############################################################################
# Once, after tailscaled starts: make the admin user Tailscale's operator
# (system_files/usr/lib/systemd/system/greatlem0n-tailscale-operator.service
# runs /usr/libexec/greatlem0n-tailscale-operator). tailscaled itself is
# enabled with its package in build/35-tailscale.sh.
systemctl enable greatlem0n-tailscale-operator.service

###############################################################################
# Podman
###############################################################################
# podman-auto-update.timer (Fedora's, from podman) on for every user, so
# quadlets labelled io.containers.autoupdate get new images daily. Bluefin
# did the same (build_files/base/17-cleanup.sh).
systemctl --global enable podman-auto-update.timer

# The fstrim and mcelog fixes are drop-ins that need no enabling:
# system_files/usr/lib/systemd/system/{fstrim,mcelog}.service.d/

echo "Zest services complete!"
