#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest GNOME Extensions
###############################################################################
# Four GNOME Shell extensions, all Fedora packages, so Fedora updates them
# together with GNOME (maintainer's choice 2026-12-02, over building them from
# source like Bluefin does):
#
#   Extension        Fedora package                        Extension ID
#   Dash to Dock     gnome-shell-extension-dash-to-dock    dash-to-dock@micxgx.gmail.com
#   Blur my Shell    gnome-shell-extension-blur-my-shell   blur-my-shell@aunetx
#   Logo Menu        gnome-shell-extension-logo-menu       logomenu@aryan_k
#   AppIndicator     gnome-shell-extension-appindicator    appindicatorsupport@rgcjonas.gmail.com
#                    (tray icons for apps such as Tailscale or Steam; added
#                    in milestone 3, inventory section 9)
#
# Where they end up: /usr/share/gnome-shell/extensions/<Extension ID>/
#
# Where they're turned on: the enabled-extensions line in
# system_files/zest/usr/share/glib-2.0/schemas/zz0-greatlem0n-os.gschema.override
# (installed as /usr/share/glib-2.0/schemas/zz0-greatlem0n-os.gschema.override).
# build/zest/build.sh compiles it at the end of the config phase.
# That's only a default: once a user turns any extension on or off, their own
# list wins.
#
# Installed without recommended packages (install_weak_deps=False): Blur my
# Shell and Logo Menu recommend gnome-extensions-app, GNOME's Extensions app,
# which the maintainer doesn't want (2026-12-02). Extension Manager does that
# job instead and always installs, like Bazaar:
# system_files/zest/usr/share/flatpak/preinstall.d/extension-manager.preinstall.
#
# Extension Manager can turn these on and off but can't remove or update them.
# Extensions installed with Extension Manager go to
# ~/.local/share/gnome-shell/extensions/ instead, and a copy there of one of
# these wins over the image's copy.
#
# To add an extension: install its package here, add its ID to the override,
# and add both to the GNOME extensions checks in build/zest/99-checks.sh.
###############################################################################

dnf5 -y install --setopt=install_weak_deps=False \
    gnome-shell-extension-dash-to-dock \
    gnome-shell-extension-blur-my-shell \
    gnome-shell-extension-logo-menu \
    gnome-shell-extension-appindicator

echo "Zest GNOME extensions complete!"
