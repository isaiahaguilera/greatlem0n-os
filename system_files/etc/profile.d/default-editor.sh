# shellcheck shell=bash
###############################################################################
# Set vim as the default editor for CLI tools
# Covers: git, crontab, visudo, sudo -e, and anything else that respects $EDITOR
###############################################################################
# Only when the user hasn't chosen one (in the environment, environment.d,
# or a file read before this one), so their choice wins
export EDITOR="${EDITOR:-vim}"
export VISUAL="${VISUAL:-vim}"
export SUDO_EDITOR="${SUDO_EDITOR:-vim}"
