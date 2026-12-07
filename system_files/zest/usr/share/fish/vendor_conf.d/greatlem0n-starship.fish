###############################################################################
# starship prompt in fish
###############################################################################
# Turns on starship (/usr/bin/starship, build/zest/24-starship.sh) with its
# stock look, so a new account's terminal looks finished before any dotfiles
# (maintainer, 2026-12-06). Installed as
# /usr/share/fish/vendor_conf.d/greatlem0n-starship.fish; bash gets the same
# from /etc/profile.d/greatlem0n-starship.sh.
#
# Only in an interactive fish on a real terminal: scripts never run it. fish
# reads this before ~/.config/fish/config.fish, so a user's own
# `starship init` (the maintainer's dotfiles) runs after and takes over, and
# ~/.config/starship.toml applies either way. Checked in
# build/zest/99-checks.sh, "shell".
if status --is-interactive; and test "$TERM" != dumb; and command -q starship
    starship init fish | source
end
