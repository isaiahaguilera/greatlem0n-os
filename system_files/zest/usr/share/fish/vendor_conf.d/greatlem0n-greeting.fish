###############################################################################
# no "Welcome to fish" greeting
###############################################################################
# fish prints its greeting only when fish_greeting is unset, so an empty one
# turns it off; bash prints nothing at start either (maintainer, 2026-12-07).
# Installed as /usr/share/fish/vendor_conf.d/greatlem0n-greeting.fish.
#
# Only when nobody set a greeting: `set -q` also sees a universal one a user
# saved (`set -U fish_greeting …`), and fish reads this before
# ~/.config/fish/config.fish, so the user's own setting wins either way. A
# global variable, not `set -U` (that would write into each user's own fish
# files) and not an empty fish_greeting function (defined this early, it
# would beat one in ~/.config/fish/functions/). Checked in
# build/zest/99-checks.sh, "shell".
set -q fish_greeting; or set -g fish_greeting
