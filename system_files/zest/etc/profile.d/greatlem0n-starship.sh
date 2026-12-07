# shellcheck shell=sh
###############################################################################
# starship prompt in bash
###############################################################################
# Turns on starship (/usr/bin/starship, build/zest/24-starship.sh) with its
# stock look, so a new account's terminal looks finished before any dotfiles
# (maintainer, 2026-12-06). Installed as /etc/profile.d/greatlem0n-starship.sh;
# bash reads it through /etc/bashrc (from ~/.bashrc) or /etc/profile (login
# shells). fish gets the same from
# /usr/share/fish/vendor_conf.d/greatlem0n-starship.fish.
#
# Only in an interactive bash on a real terminal: scripts, `ssh host command`
# and scp never run it. A user's own `starship init` (in ~/.bashrc, read
# after this) takes over, and ~/.config/starship.toml applies either way.
# Checked in build/zest/99-checks.sh, "shell".
if [ -n "${BASH_VERSION-}" ] && [ "${TERM-}" != dumb ] && command -v starship >/dev/null 2>&1; then
    case $- in
    *i*) eval "$(starship init bash)" ;;
    esac
fi
