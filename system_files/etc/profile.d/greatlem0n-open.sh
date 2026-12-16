# shellcheck shell=sh
###############################################################################
# `open` opens a file or link in its default app, quietly, as on macOS
###############################################################################
# Kept from Bluefin's open.sh (inventory section 5). Installed as
# /etc/profile.d/greatlem0n-open.sh, read by bash and zsh login shells.
# Fish has its own `open`.
alias open="xdg-open &>/dev/null"
