###############################################################################
# Set vim as the default editor for CLI tools
# Covers: git, crontab, visudo, sudo -e, and anything else that respects $EDITOR
###############################################################################
# Only when the user hasn't chosen one: a global variable set here would
# hide their universal one (`set -Ux EDITOR nano`) or an exported one
set -q EDITOR; or set -gx EDITOR vim
set -q VISUAL; or set -gx VISUAL vim
set -q SUDO_EDITOR; or set -gx SUDO_EDITOR vim
