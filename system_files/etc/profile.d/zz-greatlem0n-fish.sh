# shellcheck shell=sh
###############################################################################
# fish for people, bash for everything else
###############################################################################
# Every account's login shell stays bash, so scripts, `ssh host command`,
# scp, VS Code Remote and other tools get bash. A person typing in a terminal
# (or an SSH login) gets fish instead: an interactive bash on a real terminal
# swaps itself for fish (maintainer, 2026-12-06; the system-wide version of
# the AUTO_FISH hand-off in their .zshrc). Installed as
# /etc/profile.d/zz-greatlem0n-fish.sh: bash reads it through /etc/bashrc
# (from ~/.bashrc) or /etc/profile (login shells), and the zz- prefix makes it
# run after the other profile.d files, so their settings (Homebrew, Flatpak)
# are already in place. The switch skips the PATH setup in Fedora's ~/.bashrc.
# /usr/share/fish/vendor_conf.d/greatlem0n-local-bin.fish adds ~/.local/bin
# and ~/bin before fish reads the user's config.fish.
#
# Stays in bash:
#   - root (sudo -i and rescue logins stay plain)
#   - a bash started from fish (typing `bash` in fish gives a real bash)
#   - `bash -c '...'` (the command runs in bash)
#   - AUTO_FISH=0 bash (for one shell)
#   - after `zest toggle-fish` (custom/zest/system.just), which
#     creates ~/.config/greatlem0n-os/no-auto-fish; running it again removes
#     the file. A file because this runs before ~/.bashrc, too early for a
#     setting there.
# Checked in build/99-checks.sh, "shell".
if [ -n "${BASH_VERSION-}" ] && [ -z "${BASH_EXECUTION_STRING-}" ] &&
    [ "${AUTO_FISH-1}" != 0 ] && [ "$(id -u)" -ne 0 ] &&
    [ -t 0 ] && [ -t 1 ] && [ "${TERM-}" != dumb ] && [ -z "${SSH_ORIGINAL_COMMAND-}" ] &&
    [ ! -e "${XDG_CONFIG_HOME:-$HOME/.config}/greatlem0n-os/no-auto-fish" ] &&
    [ "$(cat "/proc/$PPID/comm" 2>/dev/null)" != fish ] &&
    command -v fish >/dev/null 2>&1; then
    case $- in
    *i*)
        # shellcheck disable=SC3044 # only reached in bash (BASH_VERSION above)
        if shopt -q login_shell; then
            exec fish --login
        else
            exec fish
        fi
        ;;
    esac
fi
