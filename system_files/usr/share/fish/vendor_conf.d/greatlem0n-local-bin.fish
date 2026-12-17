# Restore Fedora's user command directories in interactive fish. The switch in
# /etc/profile.d/zz-greatlem0n-fish.sh happens before ~/.bashrc adds them.
# build/build.sh installs this as /usr/share/fish/vendor_conf.d/greatlem0n-local-bin.fish.
# build/99-checks.sh checks the order and the root and script exceptions.
#
# --path changes only this shell's PATH. Skip missing directories and leave
# entries already on PATH where the user put them.
if status is-interactive; and test "$EUID" -ne 0
    fish_add_path --path "$HOME/.local/bin" "$HOME/bin"
end
