###############################################################################
# Homebrew in fish
###############################################################################
# Zest's replacement for ublue-os/brew's ublue-brew.fish (inventory section 5,
# fish files): the same job with $HOMEBREW_PREFIX instead of three
# `brew --prefix` calls. Installed as
# /usr/share/fish/vendor_conf.d/greatlem0n-brew.fish; bash and zsh get the
# same from /etc/profile.d/brew.sh (copied in Containerfile.zest).
#
# Homebrew's folders go after the system's in PATH, so a formula never
# replaces a system program (such as dbus).
if status --is-interactive; and test -x /home/linuxbrew/.linuxbrew/bin/brew
    /home/linuxbrew/.linuxbrew/bin/brew shellenv fish | source
    fish_add_path --move --append --path $HOMEBREW_PREFIX/bin $HOMEBREW_PREFIX/sbin

    for dir in $HOMEBREW_PREFIX/share/fish/completions $HOMEBREW_PREFIX/share/fish/vendor_completions.d
        if test -d $dir
            set -ga fish_complete_path $dir
        end
    end
end
