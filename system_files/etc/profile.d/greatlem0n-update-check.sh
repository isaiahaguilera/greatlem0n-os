# shellcheck shell=sh
###############################################################################
# Terminal lines when system updates stop, a downloaded one waits long, or
# firmware updates are available
###############################################################################
# Prints /usr/libexec/greatlem0n-update-check's lines (if any) when a terminal
# or SSH login opens. Installed as /etc/profile.d/greatlem0n-update-check.sh:
# bash reads it through /etc/bashrc or /etc/profile. Its name sorts before
# zz-greatlem0n-fish.sh, so the line prints in bash just before the hand-off
# to fish, and this one file covers both shells.
#
# Quiet by design: only an interactive shell on a terminal prints it, so
# nothing in `ssh host cmd`, scp, VS Code Remote, `bash -c` or `bash -ic`
# (editors read the environment that way); nothing for root, nothing
# without a session folder, and never an error. The result is cached per
# user in $XDG_RUNTIME_DIR/greatlem0n-update-check and reused for 60
# minutes, so opening a terminal stays instant (rpm-ostree runs at most once
# an hour).
#
# Test overrides: GREATLEM0N_UPDATE_CHECK (the script to run), GREATLEM0N_UID
# (instead of `id -u`). Tested by build/tests/update-check.sh, run in
# every build by build/99-checks.sh.
case $- in
*i*)
    _gl_uid=${GREATLEM0N_UID:-$(id -u)}
    if [ "$_gl_uid" != 0 ] && [ -t 1 ] && [ -z "${BASH_EXECUTION_STRING-}" ] &&
        [ -n "${XDG_RUNTIME_DIR-}" ] && [ -w "${XDG_RUNTIME_DIR-}" ]; then
        _gl_check=${GREATLEM0N_UPDATE_CHECK:-/usr/libexec/greatlem0n-update-check}
        _gl_cache=$XDG_RUNTIME_DIR/greatlem0n-update-check
        # Refresh a missing or hour-old cache; a temporary file per shell so
        # two terminals opening at once don't mix their writes
        if [ -z "$(find "$_gl_cache" -mmin -60 2>/dev/null)" ] && [ -x "$_gl_check" ]; then
            "$_gl_check" >"$_gl_cache.$$" 2>/dev/null
            mv -f "$_gl_cache.$$" "$_gl_cache" 2>/dev/null || rm -f "$_gl_cache.$$"
        fi
        if [ -s "$_gl_cache" ]; then
            cat "$_gl_cache" 2>/dev/null
        fi
    fi
    unset _gl_uid _gl_check _gl_cache
    ;;
esac
