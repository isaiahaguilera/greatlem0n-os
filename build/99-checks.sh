#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest Image Self-Checks
###############################################################################
# Runs last in every zest build (build/build.sh). Fails the build if
# anything the image promises is missing, or anything that must not be there
# (a Bluefin-only file, a leftover third-party repo) is present.
#
# The helpers record failures instead of exiting, so one run lists every
# problem. A command whose output is compared gets `|| true` inside its
# $(...): under set -e a failing one would otherwise end the script there,
# with no message and no failure list. Add checks for a new step under a "# --- Task N: <name> ---" or
# similar comment.
###############################################################################

FAILURES=()

fail() {
    FAILURES+=("$*")
}

# require_pkg PKG... : each package is installed
require_pkg() {
    local pkg
    for pkg in "$@"; do
        rpm -q "$pkg" >/dev/null 2>&1 || fail "package missing: $pkg"
    done
}

# forbid_pkg PKG... : no package is installed
forbid_pkg() {
    local pkg
    for pkg in "$@"; do
        if rpm -q "$pkg" >/dev/null 2>&1; then
            fail "package present: $pkg"
        fi
    done
}

# require_vendor VENDOR PKG... : each package is installed and from VENDOR
require_vendor() {
    local vendor="$1" pkg actual
    shift
    for pkg in "$@"; do
        if ! actual="$(rpm -q --qf '%{VENDOR}' "$pkg" 2>/dev/null)"; then
            fail "package missing: $pkg (want vendor $vendor)"
        elif [[ "$actual" != "$vendor" ]]; then
            fail "wrong vendor: $pkg is from '$actual', want '$vendor'"
        fi
    done
}

# require_enabled UNIT... : each unit is enabled
require_enabled() {
    local unit
    for unit in "$@"; do
        systemctl is-enabled --quiet "$unit" 2>/dev/null || fail "unit not enabled: $unit"
    done
}

# require_disabled UNIT... : no unit is enabled
require_disabled() {
    local unit
    for unit in "$@"; do
        if systemctl is-enabled --quiet "$unit" 2>/dev/null; then
            fail "unit enabled: $unit"
        fi
    done
}

# require_file PATH... : each path exists (file or directory)
require_file() {
    local path
    for path in "$@"; do
        [[ -e "$path" ]] || fail "path missing: $path"
    done
}

# forbid_file PATH... : no path exists (file or directory)
forbid_file() {
    local path
    for path in "$@"; do
        if [[ -e "$path" ]]; then
            fail "path present: $path"
        fi
    done
}

# require_tmpfiles PATH... : each path has a systemd-tmpfiles entry, so it is
# created on machines installed before the package that needs it was added
require_tmpfiles() {
    local path config
    config="$(systemd-tmpfiles --cat-config 2>/dev/null || true)"
    for path in "$@"; do
        grep -Eq "^[dDvqQ][[:space:]]+${path}[[:space:]]" <<<"$config" \
            || fail "no tmpfiles.d entry: $path"
    done
}

# require_only_keys PATTERN... : every package signing key in the RPM database
# (gpg-pubkey) matches one of the extended regexes, so the image trusts only
# the repos zest uses (inventory section 1)
require_only_keys() {
    local summary pattern ok
    while IFS= read -r summary; do
        ok=
        for pattern in "$@"; do
            if [[ "$summary" =~ $pattern ]]; then
                ok=1
                break
            fi
        done
        [[ -n "$ok" ]] || fail "unexpected signing key: $summary"
    done < <(rpm -qa gpg-pubkey --qf '%{SUMMARY}\n')
}

###############################################################################
# --- Task 2: skeleton ---
###############################################################################
require_pkg gdm gnome-shell gnome-remote-desktop openssh-server \
    zsh fish tmux keychain git stow rclone fail2ban gparted ghostty \
    libvirt-daemon-kvm libvirt-daemon-config-network qemu-kvm virt-install \
    code cloudflared claude-desktop-unofficial
forbid_pkg firefox
require_enabled sshd.service podman.socket
require_file /etc/pki/containers/greatlem0n-os.pub \
    /etc/containers/registries.d/greatlem0n-os.yaml \
    /etc/ssh/sshd_config.d/50-security.conf

# Every repo file added during the build is removed after install (repos
# don't work at runtime in bootc images; inventory, 2026-12-03). Fedora 45
# ships none in /etc/yum.repos.d, so the folder must be empty: this also
# catches the next third-party or COPR repo a script forgets
if compgen -G '/etc/yum.repos.d/*' >/dev/null; then
    fail "repo files left in /etc/yum.repos.d: $(printf '%s ' /etc/yum.repos.d/*)"
fi

# Signature policy: our image must be signed, everything else stays allowed.
# Same shape as :stable's policy: the default is reject, and each transport
# has an open "" entry. `bootc switch --enforce-container-sigpolicy` refuses
# a default of insecureAcceptAnything (found 2026-12-08, switching the VM).
# Our rule is compared whole: with a wrong key path or identity, machines would
# refuse every later update. The key file is checked just above.
jq -e '.transports.docker["ghcr.io/isaiahaguilera/greatlem0n-os"] == [{
        type: "sigstoreSigned",
        keyPath: "/etc/pki/containers/greatlem0n-os.pub",
        signedIdentity: {type: "matchRepository"}
    }]' \
    /etc/containers/policy.json >/dev/null 2>&1 \
    || fail "policy.json: the rule for ghcr.io/isaiahaguilera/greatlem0n-os isn't the expected one (type, key path, identity)"
jq -e '.default[0].type == "reject"' \
    /etc/containers/policy.json >/dev/null 2>&1 \
    || fail "policy.json: default is not reject (bootc can't enforce signatures otherwise)"
for transport in docker docker-daemon atomic containers-storage dir oci oci-archive docker-archive tarball; do
    jq -e --arg t "$transport" '.transports[$t][""][0].type == "insecureAcceptAnything"' \
        /etc/containers/policy.json >/dev/null 2>&1 \
        || fail "policy.json: $transport images are no longer allowed"
done

###############################################################################
# --- Proton Mail Bridge, Lumo and the Drive CLI (build/14-proton.sh) ---
###############################################################################
# Signatures, checksum and versions are checked at install. Here: all are in the
# image, every library they link to exists (each RPM lists its needs by hand,
# so one could be forgotten), and the build-only minisign is gone
require_pkg protonmail-bridge lumo
forbid_pkg minisign
# oo7 is Fedora 45's keyring. Bridge's RPM recommends gnome-keyring, which
# would answer for saved passwords in its place
require_pkg oo7-daemon
forbid_pkg gnome-keyring
for program in /usr/lib/protonmail/bridge/{proton-bridge,bridge,bridge-gui} \
    /usr/bin/lumo-desktop /usr/bin/proton-drive; do
    if [[ ! -x "$program" ]]; then
        fail "not executable: $program"
    elif missing_libs="$(ldd "$program" 2>&1 | grep 'not found')"; then
        fail "$program needs missing libraries: $missing_libs"
    fi
done
[[ -x /usr/bin/protonmail-bridge ]] || fail "not executable: /usr/bin/protonmail-bridge"
if compgen -G '/etc/xdg/autostart/*[Pp]roton*' >/dev/null || compgen -G '/etc/xdg/autostart/*[Ll]umo*' >/dev/null; then
    fail "Bridge or Lumo starts at login (the maintainer wants neither to)"
fi

###############################################################################
# --- Task 3: foundation (negativo17 codecs, Flathub; copied from ublue-os/main) ---
###############################################################################
require_vendor negativo17.org mesa-dri-drivers mesa-vulkan-drivers libva \
    ffmpeg ffmpeg-libs libavcodec libfdk-aac x264-libs x265-libs
# (heif-pixbuf-loader and fdk-aac are installed by name but are only provides
# on F45: gdk-pixbuf2 and negativo17's libfdk-aac, so they aren't checked here)
require_pkg ffmpegthumbnailer libheif libva-utils pipewire-libs-extra
forbid_pkg ffmpeg-free libavcodec-free fedora-flathub-remote \
    fedora-third-party gnome-software-rpm-ostree
require_file /etc/flatpak/remotes.d/flathub.flatpakrepo
require_enabled flatpak-add-flathub-repos.service
require_disabled flatpak-add-fedora-repos.service

###############################################################################
# --- FlatPark: a second app store in Bazaar (build/10-foundation.sh, system_files/, build/40-flatpaks.sh) ---
###############################################################################
# Bluefin's setup (ublue-os/bluefin #5164 and #5260) at Bluefin's paths, so a
# PC switching from Bluefin keeps its FlatPark remote working (maintainer,
# 2026-12-10)
flatpark_repo=/usr/share/flatpak/remotes.d/flatpark.flatpakrepo
flatpark_filter=/usr/share/flatpak/flatpark.filter
require_file "$flatpark_repo" "$flatpark_filter" \
    /usr/lib/systemd/system/flatpark-filter-copy.path \
    /usr/lib/systemd/system/flatpark-filter-copy.service \
    /usr/lib/systemd/system/flatpark-metadata-sync.service \
    /usr/lib/systemd/system/flatpark-metadata-sync.timer
if [[ -f "$flatpark_repo" ]]; then
    grep -qx 'Url=https://dl.flatpark.org/' "$flatpark_repo" ||
        fail "FlatPark remote file doesn't point at dl.flatpark.org"
    grep -qx "Filter=$flatpark_filter" "$flatpark_repo" ||
        fail "FlatPark remote file doesn't use $flatpark_filter"
    # The signing keys must read as OpenPGP keys (the file comes from
    # FlatPark at build time, with every key FlatPark signs with). gpg gets a
    # throwaway home folder: the image's /root points to a folder that
    # doesn't exist until boot
    gpg_home=$(mktemp -d)
    grep -q '^pub:' <<<"$(grep '^GPGKey=' "$flatpark_repo" | cut -d= -f2- |
        base64 -d 2>/dev/null |
        gpg --homedir "$gpg_home" --show-keys --with-colons 2>/dev/null)" ||
        fail "FlatPark remote file has no readable signing key"
    rm -rf "$gpg_home"
fi
# flatpak refuses the whole remote if one filter line is wrong, so allow only
# comments, blank lines and "deny app/ID/*"
if [[ -f "$flatpark_filter" ]]; then
    grep -q '^deny app/' "$flatpark_filter" || fail "FlatPark filter denies nothing"
    if grep -qvE '^(#.*|deny app/[A-Za-z0-9._-]+/\*|)$' "$flatpark_filter"; then
        fail "FlatPark filter has a line flatpak can't read"
    fi
fi
# The filter copy lets sandboxed Bazaar read the filter; the metadata sync
# fixes the remote's saved setup as root, which Bazaar can't do from its sandbox
require_enabled flatpark-filter-copy.path flatpark-metadata-sync.timer
grep -q -- '--update-metadata' <<<"$(flatpak remote-modify --help 2>/dev/null)" ||
    fail "flatpak remote-modify has no --update-metadata (flatpark-metadata-sync.service needs it)"

###############################################################################
# --- Task 4: tools kept from Bluefin ---
###############################################################################
require_pkg distrobox just smartmontools fastfetch
require_enabled smartd.service

###############################################################################
# --- Apps: Bazaar and Extension Manager always, the rest on request (build/40-flatpaks.sh) ---
###############################################################################
# Bazaar replaces GNOME Software and installs at every boot, so the image
# always has an app store
forbid_pkg gnome-software
require_enabled flatpak-preinstall.service
# Also always installed: Extension Manager (replaces GNOME's Extensions
# app), Mission Center (Ctrl+Shift+Esc and Logo Menu's System Monitor
# button open it; maintainer, 2026-12-07) and Brave, so a fresh install has
# a web browser (maintainer, 2026-12-07). File, then app ID:
while read -r list app; do
    grep -qF "[Flatpak Preinstall $app]" "/usr/share/flatpak/preinstall.d/$list.preinstall" 2>/dev/null ||
        fail "$app missing from /usr/share/flatpak/preinstall.d/$list.preinstall"
done <<'PREINSTALL'
bazaar io.github.kolunmi.Bazaar
extension-manager com.mattjakeman.ExtensionManager
mission-center io.missioncenter.MissionCenter
brave com.brave.Browser
PREINSTALL
forbid_pkg gnome-extensions-app
# The full list ships where flatpak doesn't read it, and nothing in /etc turns
# it on, so a fresh install stays bare until `zest install-flatpaks` creates
# the marker and links the lists
require_file /usr/lib/greatlem0n-os/flatpaks/default.preinstall
forbid_file /etc/greatlem0n-os/flatpaks-on
if [[ -L /etc/flatpak/preinstall.d ]] || compgen -G '/etc/flatpak/preinstall.d/*.preinstall' >/dev/null; then
    fail "Flatpak lists in /etc/flatpak/preinstall.d would install at boot"
fi
# Before each boot's sync, the links follow the image's lists (added, renamed
# or dropped ones); a folder that's a link instead would block image updates
[[ -x /usr/libexec/greatlem0n-flatpak-links ]] || fail "not executable: /usr/libexec/greatlem0n-flatpak-links"
grep -qx 'ExecStartPre=/usr/libexec/greatlem0n-flatpak-links' \
    /usr/lib/systemd/system/flatpak-preinstall.service ||
    fail "flatpak-preinstall.service doesn't run greatlem0n-flatpak-links first"
grep -q '^TimeoutStartSec=' /usr/lib/systemd/system/flatpak-preinstall.service ||
    fail "flatpak-preinstall.service has no TimeoutStartSec (a stuck download would never be retried)"
[[ -d /etc/flatpak/preinstall.d && ! -L /etc/flatpak/preinstall.d ]] ||
    fail "/etc/flatpak/preinstall.d must be a real folder, or ostree can't merge /etc on updates"
# The folder for Flatpak apps' D-Bus service files must exist before the
# first login, or apps installed during that session won't open from the menu
require_tmpfiles /var/lib/flatpak/exports/share/dbus-1/services

###############################################################################
# --- GNOME extensions (build/30-gnome-extensions.sh) ---
###############################################################################
# Each extension's package is installed and its folder is where GNOME looks
require_pkg gnome-shell-extension-dash-to-dock gnome-shell-extension-blur-my-shell \
    gnome-shell-extension-logo-menu gnome-shell-extension-appindicator
require_file /usr/share/gnome-shell/extensions/dash-to-dock@micxgx.gmail.com \
    /usr/share/gnome-shell/extensions/blur-my-shell@aunetx \
    /usr/share/gnome-shell/extensions/logomenu@aryan_k \
    /usr/share/gnome-shell/extensions/appindicatorsupport@rgcjonas.gmail.com
# The compiled defaults turn them on (zz0-greatlem0n-os.gschema.override):
# see org.gnome.shell enabled-extensions in the GNOME defaults table below.
# The list is matched exactly, so Fedora's background logo stays off: it
# would stamp the Fedora logo on the default wallpaper (the maintainer's
# own logo)

###############################################################################
# --- libvirt /var folders (tmpfiles.d) ---
###############################################################################
# /var in the image only reaches a machine at first install, so libvirt's
# folders need tmpfiles.d entries (system_files/usr/lib/tmpfiles.d/)
require_tmpfiles /var/lib/libvirt /var/lib/libvirt/boot /var/lib/libvirt/dnsmasq \
    /var/lib/libvirt/filesystems /var/lib/libvirt/images /var/lib/libvirt/network \
    /var/lib/libvirt/qemu /var/lib/libvirt/qemu/checkpoint /var/lib/libvirt/qemu/dump \
    /var/lib/libvirt/qemu/nvram /var/lib/libvirt/qemu/ram /var/lib/libvirt/qemu/save \
    /var/lib/libvirt/qemu/snapshot /var/lib/libvirt/qemu/varstore \
    /var/lib/libvirt/secrets /var/lib/libvirt/swtpm /var/lib/swtpm-localca \
    /var/log/libvirt /var/log/libvirt/qemu /var/cache/libvirt /var/cache/libvirt/qemu

###############################################################################
# --- zest command (system recipes, plain just) ---
###############################################################################
# /usr/bin/zest is an executable justfile built by 02-system-config.sh from custom/zest/*.just
require_file /usr/bin/zest
[[ -x /usr/bin/zest ]] || fail "not executable: /usr/bin/zest"
if zest_recipes="$(just --justfile /usr/bin/zest --summary 2>&1)"; then
    for recipe in install-flatpaks tailscale-exit-node toggle-sudo update toggle-updates bios toggle-fish; do
        # --summary lists names on one line; match whole names only
        grep -qxF -- "$recipe" < <(tr ' ' '\n' <<<"$zest_recipes") || fail "zest recipe missing: $recipe"
    done
else
    fail "/usr/bin/zest does not parse: $zest_recipes"
fi
forbid_file /usr/share/ublue-os/just

###############################################################################
# --- Milestone 3: foundation (build/10-foundation.sh) ---
###############################################################################
# Old Intel GPUs' hardware video (kept "for now", inventory section 1)
require_pkg intel-vaapi-driver
# Keys of the repos zest uses only: Fedora, negativo17, the ghostty COPR,
# VS Code, cloudflared, Claude Desktop, Tailscale
require_only_keys '^Fedora \(45\)' '^Simone Caronni \(negativo17\.org\)' \
    '^scottames_ghostty ' '^Microsoft \(Release signing\)' \
    '^CloudFlare Software Packaging' '^Claude Desktop Debian ' \
    '^Tailscale Inc\. \(Package repository signing key\)'

###############################################################################
# --- Milestone 3: updates (system_files/usr/lib/systemd/system/greatlem0n-update-*, build/60-services.sh) ---
###############################################################################
# zest's replacement for uupd: stage the system image and update Flatpaks at
# 4 am, never on battery, never a reboot
require_enabled greatlem0n-update-system.timer greatlem0n-update-flatpak.timer \
    greatlem0n-update-brew.timer
# Fedora's own updaters stay off: bootc-fetch-apply-updates reboots by itself
require_disabled bootc-fetch-apply-updates.timer rpm-ostreed-automatic.timer
for unit in greatlem0n-update-system greatlem0n-update-flatpak greatlem0n-update-brew; do
    grep -qx 'ConditionACPower=true' "/usr/lib/systemd/system/$unit.service" 2>/dev/null ||
        fail "$unit.service runs on battery (or is missing)"
    grep -qx 'OnCalendar=\*-\*-\* 04:00:00' "/usr/lib/systemd/system/$unit.timer" 2>/dev/null ||
        fail "$unit.timer isn't at 4 am (or is missing)"
done
grep -qx 'ExecStart=/usr/bin/bootc upgrade' /usr/lib/systemd/system/greatlem0n-update-system.service 2>/dev/null ||
    fail "greatlem0n-update-system.service must stage with plain 'bootc upgrade'"
# `zest update` updates system Flatpaks through sudo: over SSH or RDP (not a
# local session) polkit refuses a user's system Flatpak update
grep -q '^    sudo flatpak update --system ' /usr/bin/zest ||
    fail "zest update must update system Flatpaks with sudo (polkit refuses remote sessions)"
# Updates turned off with `zest toggle-updates` stay off, even for an update
# timer a later image adds: every update service skips while the marker exists
# Each also has a start timeout: a oneshot has none by default, so an update
# stuck on the network would stay "activating" and every later 4 am run would
# find it still running, until a reboot (review, 2026-12-10)
for service in /usr/lib/systemd/system/greatlem0n-update-*.service; do
    grep -qx 'ConditionPathExists=!/etc/greatlem0n-os/updates-off' "$service" ||
        fail "$(basename "$service") ignores the updates-off marker"
    grep -q '^TimeoutStartSec=' "$service" ||
        fail "$(basename "$service") has no TimeoutStartSec (a stuck update would block the later ones)"
done
if grep -q -- '^ExecStart=.*--apply' /usr/lib/systemd/system/greatlem0n-update-*.service 2>/dev/null; then
    fail "an update service applies the update (reboots)"
fi

###############################################################################
# --- Milestone 3: recovery (system_files/, build/60-services.sh) ---
###############################################################################
# After an update merges /etc, rebuild the CA trust store (Fedora's own unit,
# in the base image since 45.20261205) and the crypto-policy files (copied
# from ublue-os/main; Fedora bootc MR 663). Never both CA units: they race
require_file /usr/lib/systemd/system/atomic-update-ca-trust.service
forbid_file /usr/lib/systemd/system/bootc-update-ca-trust.service
require_enabled bootc-update-crypto-policies.service
if compgen -G '/usr/lib/systemd/system/atomic-update-crypto*' >/dev/null; then
    fail "Fedora now ships its own crypto-policies refresh: drop bootc-update-crypto-policies.service"
fi
# Emergency and rescue shells work with root locked (from fedora-coreos-config)
[[ -x /usr/lib/systemd/system-generators/coreos-sulogin-force-generator ]] ||
    fail "not executable: /usr/lib/systemd/system-generators/coreos-sulogin-force-generator"
# (If Fedora starts shipping either file, build/build.sh's collision
# check fails the build, so zest's copy gets dropped)

###############################################################################
# --- Milestone 3: Tailscale (build/35-tailscale.sh, build/60-services.sh) ---
###############################################################################
require_pkg tailscale
require_enabled tailscaled.service greatlem0n-tailscale-operator.service
# The operator job hangs off tailscaled (WantedBy=tailscaled.service), so it
# never starts tailscaled itself: a user who disables tailscaled keeps it off
[[ -L /etc/systemd/system/tailscaled.service.wants/greatlem0n-tailscale-operator.service ]] ||
    fail "greatlem0n-tailscale-operator.service isn't wanted by tailscaled.service"
if grep -q '^Requires=.*tailscaled' /usr/lib/systemd/system/greatlem0n-tailscale-operator.service 2>/dev/null; then
    fail "greatlem0n-tailscale-operator.service requires tailscaled (would start it at boot even when disabled)"
fi
# With no wheel user (true in the image) the operator helper does nothing and
# succeeds, so a fresh install without a user yet doesn't fail its boot
if [[ -x /usr/libexec/greatlem0n-tailscale-operator ]]; then
    out="$(/usr/libexec/greatlem0n-tailscale-operator 2>&1)" ||
        fail "tailscale operator helper failed with no wheel user: $out"
    if [[ -e /var/lib/greatlem0n-os/tailscale-operator-set ]]; then
        fail "tailscale operator marker created with no wheel user"
    fi
else
    fail "not executable: /usr/libexec/greatlem0n-tailscale-operator"
fi

###############################################################################
# --- Milestone 3: Podman and service fixes (system_files/, build/60-services.sh) ---
###############################################################################
# Quadlets labelled for auto-update get updated, for every user
systemctl --global is-enabled --quiet podman-auto-update.timer 2>/dev/null ||
    fail "podman-auto-update.timer not on for users"
# fstrim on image-based roots, and mcelog skipping CPUs it doesn't support
require_file /usr/lib/systemd/system/fstrim.service.d/workaround-no-root-trim.conf \
    /usr/lib/systemd/system/mcelog.service.d/skip-unsupported-cpu.conf

###############################################################################
# --- Milestone 3: kept packages (build/20-tools.sh; inventory section 3) ---
###############################################################################
require_pkg lm_sensors lshw evtest powertop nvtop \
    pam_yubico pamu2fcfg yubikey-manager openssh-askpass \
    tcpdump traceroute net-tools \
    gcc-c++ setools-console htop vim-enhanced \
    zenity adw-gtk3-theme qadwaitadecorations-qt5 libappindicator-gtk3 \
    libayatana-appindicator-gtk3 xdg-native-messaging-proxy xdg-terminal-exec \
    flatpak-spawn \
    jetbrains-mono-fonts-all \
    libxcrypt-compat lsb_release dbus-tools \
    eza fzf zoxide gh ShellCheck \
    vim-default-editor
forbid_pkg nano-default-editor gnome-system-monitor
# yama-ptrace-enable (a weak dependency of strace) sets
# kernel.yama.ptrace_scope to 0, so any process could read the memory of any
# other process of the same user. If strace comes back, install it with
# --setopt=install_weak_deps=False
forbid_pkg yama-ptrace-enable
# Fedora's preset turns the sensors service on with lm_sensors; zest keeps
# only the sensors command (inventory section 2, Hardware sensors)
require_disabled lm_sensors.service
# Login shells: chsh stays (Bluefin deletes it), so fish and zsh must stay too
command -v chsh >/dev/null || fail "chsh missing"
for shell in /usr/bin/fish /usr/bin/zsh; do
    [[ -x "$shell" ]] || fail "login shell missing: $shell"
    grep -qx "$shell" /etc/shells || fail "not in /etc/shells: $shell"
done

###############################################################################
# --- Milestone 3: Nerd Font symbols (build/22-nerd-font-symbols.sh) ---
###############################################################################
# Same layout as the che/nerd-fonts package: the two symbol fonts, and the
# fontconfig file that makes them the fallback for icon code points
require_file /usr/share/fonts/nerd-fonts/SymbolsNerdFont-Regular.ttf \
    /usr/share/fonts/nerd-fonts/SymbolsNerdFontMono-Regular.ttf \
    /etc/fonts/conf.d/10-nerd-font-symbols.conf
grep -q '^SymbolsNerdFont' <<<"$(fc-match 'Symbols Nerd Font' 2>/dev/null)" ||
    fail "fontconfig doesn't find Symbols Nerd Font"

###############################################################################
# --- Milestone 3: GTK3 theme sync (system_files/, build/60-services.sh) ---
###############################################################################
# GTK3 apps follow dark mode: the per-user service needs the helper and the
# adw-gtk3 themes (build/20-tools.sh)
[[ -x /usr/libexec/greatlem0n-gtk3-theme-sync ]] ||
    fail "not executable: /usr/libexec/greatlem0n-gtk3-theme-sync"
require_file /usr/share/themes/adw-gtk3-dark
systemctl --global is-enabled --quiet greatlem0n-gtk3-theme-sync.service 2>/dev/null ||
    fail "greatlem0n-gtk3-theme-sync.service not on for users"

###############################################################################
# --- Milestone 3: shell (build/24-starship.sh, system_files/) ---
###############################################################################
# starship is in the image and on by default (maintainer, 2026-12-06), with
# its stock look, in interactive bash and fish; a user's own `starship init`
# (the maintainer's dotfiles) runs after and takes over
starship --version >/dev/null 2>&1 || fail "starship doesn't run"
require_file /etc/profile.d/greatlem0n-starship.sh /usr/share/fish/vendor_conf.d/greatlem0n-starship.fish
# A new user's bash (/etc/skel/.bashrc reads /etc/bashrc, which reads
# /etc/profile.d) and an interactive fish both get starship's prompt
# (a copy of /etc/skel: starship init writes ~/.cache/starship, which must
# not ship in the image's /etc/skel)
skel_home="$(mktemp -d)"
cp -a /etc/skel/. "$skel_home/"
grep -q starship_precmd <<<"$(HOME=$skel_home TERM=xterm-256color bash -ic 'declare -F starship_precmd' </dev/null 2>/dev/null || true)" ||
    fail "interactive bash doesn't start starship"
rm -rf "$skel_home"
# Nothing the checks run may leave files in /etc/skel
[[ ! -e /etc/skel/.cache ]] || fail "something left /etc/skel/.cache in the image"
grep -q starship <<<"$(HOME=/tmp TERM=xterm-256color fish -ic 'functions fish_prompt' </dev/null 2>/dev/null)" ||
    fail "interactive fish doesn't start starship"
# ...and a script (non-interactive fish) never runs it
grep -q starship <<<"$(HOME=/tmp TERM=xterm-256color fish -c 'functions fish_prompt' </dev/null 2>/dev/null)" &&
    fail "non-interactive fish starts starship"
# No "Welcome to fish" greeting (maintainer, 2026-12-07), from
# /usr/share/fish/vendor_conf.d/greatlem0n-greeting.fish: fish only prints
# its greeting when fish_greeting is unset, so a fresh account gets it empty,
# while a greeting the user set themselves stays theirs
require_file /usr/share/fish/vendor_conf.d/greatlem0n-greeting.fish
greet_home="$(mktemp -d)"
# shellcheck disable=SC2016 # fish code: fish expands it
HOME="$greet_home" fish -c 'set -q fish_greeting; and test -z "$fish_greeting"' </dev/null 2>/dev/null ||
    fail "a fresh fish account still gets fish's greeting"
HOME="$greet_home" fish -c 'set -U fish_greeting hello' </dev/null 2>/dev/null
# shellcheck disable=SC2016 # fish code: fish expands it
[[ "$(HOME="$greet_home" fish -c 'echo $fish_greeting' </dev/null 2>/dev/null)" == hello ]] ||
    fail "zest's fish setting replaces a greeting the user set themselves"
rm -rf "$greet_home"

# fish for people, bash for everything else (maintainer, 2026-12-06): an
# interactive bash on a real terminal hands over to fish
# (/etc/profile.d/zz-greatlem0n-fish.sh), except for root, a bash started from
# fish, `bash -c`, AUTO_FISH=0 and users who ran `zest toggle-fish`. A build
# has no terminal, so a small Python program fakes one, types
# `echo RESULT-"$FISH_VERSION"-END` and reports which shell answered.
require_file /etc/profile.d/zz-greatlem0n-fish.sh
cat >/tmp/pty-shell.py <<'EOF'
import os, pty, re, select, sys, time
pid, fd = pty.fork()
if pid == 0:
    os.execvp(sys.argv[1], sys.argv[1:])
out = b""
def pump(secs):
    global out
    end = time.time() + secs
    while time.time() < end:
        if not select.select([fd], [], [], 0.1)[0]:
            continue
        try:
            data = os.read(fd, 4096)
        except OSError:
            return
        if not data:
            return
        out += data
        # fish asks the terminal what it is; answer so it doesn't wait
        if b"\x1b[c" in data or b"\x1b[0c" in data:
            os.write(fd, b"\x1b[?62;22c")
for line in (b"", b'echo RESULT-"$FISH_VERSION"-END\n', b"exit\n"):
    if line:
        os.write(fd, line)
    pump(3 if not line else 2)
try:
    os.kill(pid, 9)
except ProcessLookupError:
    pass
m = re.search(rb"RESULT-([0-9.]*)-END", out)
print("none" if not m else ("fish" if m.group(1) else "bash"))
EOF
fish_home="$(mktemp -d)"
cp /etc/skel/.bashrc "$fish_home/"
chown -R 1000:1000 "$fish_home"

# /usr/share/fish/vendor_conf.d/greatlem0n-local-bin.fish restores the PATH
# setup skipped by zz-greatlem0n-fish.sh. Start clean so the build user's
# PATH can't hide a missing directory. Compare only the three paths under
# test so Homebrew and other vendor additions don't affect the result.
# Keep USER=root even for uid 1000 to catch checks that trust the build
# user's inherited name instead of the effective uid.
require_file /usr/share/fish/vendor_conf.d/greatlem0n-local-bin.fish
check_fish_path() {
    local uid="$1" mode="$2" initial="$3" expected="$4" actual
    # shellcheck disable=SC2016 # fish expands PATH
    actual="$(setpriv --reuid "$uid" --regid "$uid" --clear-groups \
        env -i HOME="$fish_home" USER=root PATH="$initial" TERM=xterm-256color \
        fish "$mode" 'printf "%s\n" $PATH' </dev/null |
        grep -Fx -e /usr/bin -e "$fish_home/.local/bin" -e "$fish_home/bin" |
        paste -sd :)" ||
        fail "fish PATH check could not run as uid $uid ($mode)"
    [[ "$actual" == "$expected" ]] ||
        fail "fish PATH as uid $uid ($mode) from $initial gave $actual, expected $expected"
}
check_fish_path 1000 -ic /usr/bin /usr/bin
mkdir -p "$fish_home/.local/bin" "$fish_home/bin"
check_fish_path 1000 -ic /usr/bin "$fish_home/.local/bin:$fish_home/bin:/usr/bin"
existing_path="/usr/bin:$fish_home/bin:$fish_home/.local/bin"
check_fish_path 1000 -ic "$existing_path" "$existing_path"
check_fish_path 1000 -c /usr/bin /usr/bin
check_fish_path 0 -ic /usr/bin /usr/bin

# shell_in_terminal USER(root|user) COMMAND...: which shell a person would end up typing in
shell_in_terminal() {
    local who="$1"
    shift
    if [[ "$who" == root ]]; then
        # the same home (a build has no /root/.bashrc), so root's bash reads /etc/bashrc too
        HOME="$fish_home" TERM=xterm-256color timeout 30 python3 /tmp/pty-shell.py "$@" 2>/dev/null
    else
        HOME="$fish_home" TERM=xterm-256color timeout 30 setpriv --reuid 1000 --regid 1000 --clear-groups \
            python3 /tmp/pty-shell.py "$@" 2>/dev/null
    fi
}
while read -r who expected cmd; do
    got="$(shell_in_terminal "$who" bash -c "$cmd" || true)"
    [[ "$got" == "$expected" ]] || fail "terminal shell: '$cmd' as $who gives $got, expected $expected"
done <<'EOF'
user fish exec bash -i
user fish exec bash -il
user bash AUTO_FISH=0 exec bash -i
user bash exec fish -c 'bash -i'
root bash exec bash -i
EOF
# `bash -c` on a terminal runs its command in bash, never fish
# shellcheck disable=SC2016 # the shell in the terminal expands FISH_VERSION
got="$(shell_in_terminal user bash -ic 'echo RESULT-"$FISH_VERSION"-END' || true)"
[[ "$got" == bash ]] || fail "terminal shell: 'bash -ic' gives $got, expected bash"
# `zest toggle-fish` turns the hand-off off for that user, and on again
if [[ -x /usr/bin/zest ]]; then
    zest_as_user() { HOME="$fish_home" setpriv --reuid 1000 --regid 1000 --clear-groups just --justfile /usr/bin/zest toggle-fish >/dev/null 2>&1; }
    zest_as_user || fail "zest toggle-fish failed"
    [[ "$(shell_in_terminal user bash -c 'exec bash -i')" == bash ]] || fail "zest toggle-fish doesn't keep new terminals in bash"
    zest_as_user || fail "zest toggle-fish failed the second time"
    [[ "$(shell_in_terminal user bash -c 'exec bash -i')" == fish ]] || fail "zest toggle-fish doesn't switch fish back on"
fi
rm -rf "$fish_home" /tmp/pty-shell.py
require_file /etc/profile.d/greatlem0n-open.sh

###############################################################################
# --- Milestone 3: Homebrew (Containerfile brew stage, system_files/) ---
###############################################################################
# Copied from ghcr.io/ublue-os/brew: the Homebrew tarball and the service that
# unpacks it into /home/linuxbrew at first boot
require_file /usr/share/homebrew.tar.zst \
    /usr/share/fish/vendor_conf.d/greatlem0n-brew.fish
require_enabled brew-setup.service
# Left out: ublue's own update timers and the preset that would turn them on
# at a fresh install's first boot; greatlem0n-update-brew.timer replaces them
forbid_file /usr/lib/systemd/system/brew-update.service \
    /usr/lib/systemd/system/brew-update.timer \
    /usr/lib/systemd/system/brew-upgrade.service \
    /usr/lib/systemd/system/brew-upgrade.timer \
    /usr/lib/systemd/system-preset/01-homebrew.preset \
    /usr/share/fish/vendor_conf.d/ublue-brew.fish
# ublue's files arrive with Renovate's automatic digest merges, unreviewed:
# fail the build if one goes missing or stops doing what zest relies on
require_file /usr/lib/systemd/system/brew-setup.service \
    /etc/profile.d/brew.sh /etc/profile.d/brew-bash-completion.sh \
    /etc/security/limits.d/30-brew-limits.conf
# bash and zsh: Homebrew goes after the system programs in PATH
# shellcheck disable=SC2016 # brew.sh's literal text, not an expansion
grep -qF 'export PATH="${PATH}:${HOMEBREW_PREFIX}/bin' /etc/profile.d/brew.sh 2>/dev/null ||
    fail "brew.sh no longer puts Homebrew after the system programs in PATH"
# greatlem0n-update-brew.service runs as UID 1000 because brew-setup gives it
# Homebrew
grep -qF 'chown -R 1000:1000 /home/linuxbrew' /usr/lib/systemd/system/brew-setup.service 2>/dev/null ||
    fail "brew-setup.service no longer gives Homebrew to UID 1000"
# Homebrew updates as the user brew-setup.service gives it to (UID 1000)
grep -qx 'User=1000' /usr/lib/systemd/system/greatlem0n-update-brew.service 2>/dev/null ||
    fail "greatlem0n-update-brew.service must run as UID 1000 (Homebrew's owner)"
# SELinux doesn't let systemd (init_t) execute a file under /home: the
# service starts brew through /usr/bin/bash, as ublue-os/brew's units do
if grep -q '^ExecStart=/home/' /usr/lib/systemd/system/greatlem0n-update-brew.service 2>/dev/null; then
    fail "greatlem0n-update-brew.service runs brew straight from /home (SELinux denies it)"
fi
# shellcheck disable=SC2016 # the recipe's literal text, not an expansion
grep -qF '"$brew" upgrade' /usr/bin/zest || fail "zest update doesn't update Homebrew"

###############################################################################
# --- Milestone 3: Remote access (system_files/; inventory section 5) ---
###############################################################################
# The remote-session polkit rules and the Wi-Fi and Bluetooth radio switch
remote_rules=/usr/share/polkit-1/rules.d/40-greatlem0n-remote-desktop.rules
rfkill_rule=/usr/lib/udev/rules.d/90-greatlem0n-rfkill.rules
require_file "$remote_rules" "$rfkill_rule"
udevadm verify --no-style "$rfkill_rule" >/dev/null 2>&1 || fail "udev can't parse $rfkill_rule"
# Exact action IDs only: a prefix match would catch the risky actions too
if grep -qE 'action\.id\.(indexOf|startsWith|match)\(' "$remote_rules" 2>/dev/null; then
    fail "$remote_rules matches action IDs by prefix"
fi
# Every wheel rule is for remote sessions only: at the machine, Fedora's own
# answers stay (no new password prompts at the desk)
[[ "$(grep -c 'isInGroup("wheel")' "$remote_rules" 2>/dev/null)" == \
    "$(grep -c 'subject\.active && !subject\.local' "$remote_rules" 2>/dev/null)" ]] ||
    fail "a wheel rule in $remote_rules doesn't require a remote session"
# Reboot, power off, suspend and hibernate always ask (suspend and hibernate
# since 2026-12-10: a sleeping headless PC can only be woken at the machine),
# so every logind action whose policy says it implies one of them must be in
# the rules too: otherwise, once it's allowed, it goes through without
# asking for a few minutes
while read -r implier; do
    grep -qF "\"$implier\"" "$remote_rules" 2>/dev/null ||
        fail "$implier implies reboot, power off, suspend or hibernate; add it to $remote_rules"
done < <(awk '/<action id=/ { id = $0; sub(/.*id="/, "", id); sub(/".*/, "", id) }
    /policykit.imply/ && /login1\.(reboot|power-off|halt|suspend|hibernate)[ <]/ { print id }' \
    /usr/share/polkit-1/actions/org.freedesktop.login1.policy)
# polkit silently skips a rules file with a JavaScript error, so a grep can
# pass while the rules are gone. Load the zest rules files the way polkitd
# does (in order, with a stand-in polkit object) and ask them about a few
# actions and kinds of session. "-" means no rule answers, so Fedora's own
# answer stays. gjs takes newer JavaScript than polkitd's engine (duktape),
# so arrow functions, let, const and template strings are refused first
# (outside comments).
if awk '!/^[[:space:]]*\/\// && /=>|(^|[^[:alnum:]_])(let|const)[[:space:]]|`/ {
        print FILENAME ":" FNR ": " $0; found = 1 } END { exit !found }' \
    /usr/share/polkit-1/rules.d/40-greatlem0n-*.rules; then
    fail "a zest polkit rules file uses JavaScript polkitd's engine doesn't know"
fi
cat >/tmp/polkit-ask.js <<'JS'
// Usage: gjs polkit-ask.js TABLE RULES...; prints one line per wrong answer
const {GLib} = imports.gi;
const rules = [];
const polkit = {
    Result: {YES: 'yes', NO: 'no', AUTH_SELF: 'auth_self', AUTH_SELF_KEEP: 'auth_self_keep',
             AUTH_ADMIN: 'auth_admin', AUTH_ADMIN_KEEP: 'auth_admin_keep', NOT_HANDLED: '-'},
    addRule(rule) { rules.push(rule); },
    addAdminRule() {},
    log() {},
    spawn() { throw new Error('polkit.spawn is not allowed in zest rules'); },
};
const read = path => new TextDecoder().decode(GLib.file_get_contents(path)[1]);
for (const path of ARGV.slice(1)) {
    try {
        new Function('polkit', read(path))(polkit);
    } catch (e) {
        print(`${path} doesn't load (polkitd would skip it): ${e}`);
    }
}
const sessions = {
    'remote-wheel': {active: true, local: false, groups: ['wheel']},
    'remote-user': {active: true, local: false, groups: []},
    'local-wheel': {active: true, local: true, groups: ['wheel']},
    'inactive-wheel': {active: false, local: false, groups: ['wheel']},
    // gnome-remote-desktop.service: a system service, no session
    'grd-service': {active: false, local: false, groups: [], user: 'gnome-remote-desktop'},
    // the same, with the unit polkit fills in for gnome-remote-desktop.service
    'grd-unit': {active: false, local: false, groups: [], user: 'gnome-remote-desktop',
                 unit: 'gnome-remote-desktop.service'},
};
for (const line of read(ARGV[0]).split('\n')) {
    const [id, kind, expected] = line.trim().split(/\s+/);
    if (!id) continue;
    const s = sessions[kind];
    const subject = {active: s.active, local: s.local, user: s.user || 'someone',
                     system_unit: s.unit || '', isInGroup: group => s.groups.includes(group)};
    let answer = '-';
    for (const rule of rules) {
        const result = rule({id, lookup: () => ''}, subject);
        if (result && result !== '-') { answer = result; break; }
    }
    if (answer !== expected) print(`${id} for ${kind} answers ${answer}, expected ${expected}`);
}
JS
cat >/tmp/polkit-table <<'TABLE'
org.freedesktop.Flatpak.appstream-update remote-user yes
org.freedesktop.NetworkManager.wifi.scan remote-wheel yes
org.freedesktop.NetworkManager.wifi.scan remote-user -
org.freedesktop.NetworkManager.wifi.scan local-wheel -
org.freedesktop.NetworkManager.wifi.scan inactive-wheel -
org.freedesktop.Flatpak.app-install remote-wheel auth_admin_keep
org.gnome.controlcenter.user-accounts.administration remote-wheel auth_admin_keep
org.gnome.controlcenter.remote-session-helper remote-wheel auth_admin_keep
org.opensuse.cupspkhelper.mechanism.all-edit remote-wheel auth_admin_keep
org.gnome.controlcenter.remote-login-helper remote-wheel auth_admin
org.freedesktop.NetworkManager.settings.modify.system remote-wheel auth_admin
org.freedesktop.login1.reboot remote-wheel auth_admin
org.freedesktop.login1.reboot local-wheel -
org.freedesktop.login1.suspend remote-wheel auth_admin
org.freedesktop.login1.hibernate remote-wheel auth_admin
org.freedesktop.login1.suspend local-wheel -
org.debian.pcsc-lite.access_card remote-wheel yes
org.gnome.displaymanager.displayfactory.manage-user-displays grd-service -
org.gnome.displaymanager.displayfactory.manage-user-displays grd-unit -
org.gnome.displaymanager.displayfactory.manage-user-displays remote-wheel -
org.gnome.displaymanager.displayfactory.manage-user-displays local-wheel -
TABLE
if ! answers="$(gjs /tmp/polkit-ask.js /tmp/polkit-table \
    /usr/share/polkit-1/rules.d/40-greatlem0n-*.rules 2>&1)"; then
    fail "the polkit rules check itself failed: $answers"
elif [[ -n "$answers" ]]; then
    while read -r wrong; do fail "polkit: $wrong"; done <<<"$answers"
fi
# RDP logins: GDM 51.2 asks polkit before starting a remote session
# (CVE-2026-132858). Fedora's 20-gnome-remote-desktop.rules (from
# gnome-remote-desktop 51.1) lets gnome-remote-desktop.service through, and an
# RDP login worked in the VM with it alone (2026-12-16), so our own rule
# (40-greatlem0n-grd-remote-login.rules) is gone and the table above checks
# none of ours answers. Ask Fedora's rule the same way: it must still grant
# the service and nothing else, so a change there shows up here, not as a
# refused RDP login on the headless PC.
cat >/tmp/polkit-table <<'TABLE'
org.gnome.displaymanager.displayfactory.manage-user-displays grd-unit yes
org.gnome.displaymanager.displayfactory.manage-user-displays grd-service -
org.gnome.displaymanager.displayfactory.manage-user-displays remote-wheel -
org.gnome.displaymanager.displayfactory.manage-user-displays local-wheel -
TABLE
fedora_grd_rule=/usr/share/polkit-1/rules.d/20-gnome-remote-desktop.rules
if [[ ! -f "$fedora_grd_rule" ]]; then
    fail "Fedora's $fedora_grd_rule is gone; RDP logins need a rule granting manage-user-displays"
elif ! answers="$(gjs /tmp/polkit-ask.js /tmp/polkit-table "$fedora_grd_rule" 2>&1)"; then
    fail "the Fedora RDP rule check itself failed: $answers"
elif [[ -n "$answers" ]]; then
    while read -r wrong; do fail "polkit (Fedora's RDP rule): $wrong"; done <<<"$answers"
fi
rm -f /tmp/polkit-ask.js /tmp/polkit-table
[[ ! -e /usr/share/polkit-1/rules.d/40-greatlem0n-grd-remote-login.rules ]] ||
    fail "40-greatlem0n-grd-remote-login.rules is back; Fedora's rule covers RDP logins"
# Any other rule granting the action stops the build so it's looked at
if grep -lF 'org.gnome.displaymanager.displayfactory.manage-user-displays' \
    /usr/share/polkit-1/rules.d/*.rules 2>/dev/null |
    grep -vxE '/usr/share/polkit-1/rules.d/(20-gdm|20-gnome-remote-desktop)\.rules' |
    grep -q .; then
    fail "another polkit rule now grants manage-user-displays; check who it lets start remote sessions"
fi
# Smart cards for wheel over SSH and RDP (copied from Bluefin); Fedora's own
# sssd-pcsc.rules stays: zest adds a rule and removes none
require_file /usr/share/polkit-1/rules.d/40-greatlem0n-smart-card.rules \
    /usr/share/polkit-1/rules.d/sssd-pcsc.rules

###############################################################################
# --- Milestone 3: desktop config (system_files/, build/50-hidden-entries.sh) ---
###############################################################################
# GNOME animations at 0.8 of their normal length, for every user's session
grep -qx 'GNOME_SHELL_SLOWDOWN_FACTOR=0.8' /usr/lib/environment.d/60-greatlem0n-animations.conf 2>/dev/null ||
    fail "GNOME animations aren't set to 0.8"
# Default apps: PDFs in Papers, .flatpakref files in Bazaar (a grep: xdg-mime
# skips apps it can't find, and Flatpak apps aren't in the image)
grep -qx 'application/pdf=org.gnome.Papers.desktop' /etc/xdg/mimeapps.list 2>/dev/null ||
    fail "PDFs don't open in Papers by default"
grep -qx 'application/vnd.flatpak.ref=io.github.kolunmi.Bazaar.desktop' /etc/xdg/mimeapps.list 2>/dev/null ||
    fail ".flatpakref files don't open in Bazaar by default"
# The first-login wizard skips the third-party repos page: Fedora's own
# vendor.conf does it today; if that stops, add zest's own in /etc
grep -qx 'skip=software' /usr/share/gnome-initial-setup/vendor.conf 2>/dev/null ||
    fail "Fedora's gnome-initial-setup vendor.conf no longer skips the software page"
# htop and nvtop stay out of the app grid (they run in a terminal)
for entry in htop nvtop; do
    grep -qx 'NoDisplay=true' "/usr/share/applications/$entry.desktop" 2>/dev/null ||
        fail "$entry.desktop isn't hidden"
done

###############################################################################
# --- Milestone 3: GNOME defaults (zz0-greatlem0n-os.gschema.override, system_files/etc/dconf/db/distro.d/50-greatlem0n-shortcuts) ---
###############################################################################
# Each default as GSettings compiles it (inventory section 9): schema, key,
# then the value exactly as `gsettings get` prints it. Read as a GNOME
# session reads it (XDG_CURRENT_DESKTOP=GNOME): Fedora's GNOME-only sections,
# such as [org.gnome.mutter:GNOME] dynamic-workspaces=true, beat a plain one
while read -r schema key expected; do
    [[ -z "$schema" || "$schema" == \#* ]] && continue
    actual="$(XDG_CURRENT_DESKTOP=GNOME GSETTINGS_BACKEND=memory gsettings get "$schema" "$key" 2>&1 || true)"
    [[ "$actual" == "$expected" ]] || fail "GNOME default $schema $key is $actual, expected $expected"
done <<'DEFAULTS'
org.gnome.shell favorite-apps ['org.gnome.Nautilus.desktop', 'com.mitchellh.ghostty.desktop']
org.gnome.shell enabled-extensions ['dash-to-dock@micxgx.gmail.com', 'blur-my-shell@aunetx', 'logomenu@aryan_k', 'appindicatorsupport@rgcjonas.gmail.com']
org.gnome.desktop.background picture-uri 'file:///usr/share/backgrounds/greatlem0n-os/two-thumbs-up-lemon.png'
org.gnome.desktop.background picture-uri-dark 'file:///usr/share/backgrounds/greatlem0n-os/two-thumbs-up-lemon.png'
org.gnome.desktop.background picture-options 'centered'
org.gnome.desktop.background primary-color '#2C8A22'
org.gnome.desktop.background color-shading-type 'solid'
org.gnome.desktop.screensaver picture-uri 'file:///usr/share/backgrounds/greatlem0n-os/two-thumbs-up-lemon.png'
org.gnome.desktop.screensaver picture-options 'centered'
org.gnome.desktop.screensaver primary-color '#2C8A22'
org.gnome.desktop.screensaver color-shading-type 'solid'
org.gnome.shell.extensions.dash-to-dock show-trash true
org.gnome.desktop.interface clock-show-weekday true
org.gnome.desktop.interface enable-hot-corners false
org.gnome.desktop.interface font-antialiasing 'rgba'
org.gnome.desktop.interface font-name 'Adwaita Sans 11'
org.gnome.desktop.interface document-font-name 'Adwaita Sans 12'
org.gnome.desktop.interface monospace-font-name 'JetBrains Mono 11'
org.gnome.desktop.interface gtk-theme 'adw-gtk3'
org.gnome.desktop.interface accent-color 'green'
org.gnome.desktop.interface clock-format '12h'
org.gnome.desktop.wm.preferences button-layout ':minimize,maximize,close'
org.gnome.desktop.wm.preferences num-workspaces 1
org.gnome.desktop.wm.preferences titlebar-font 'Adwaita Sans Bold 12 @wght=700'
org.gnome.mutter center-new-windows true
org.gnome.mutter dynamic-workspaces false
org.gnome.mutter check-alive-timeout uint32 20000
org.gnome.desktop.wm.keybindings show-desktop ['<Super>d']
org.gnome.desktop.wm.keybindings switch-applications ['<Super>Tab']
org.gnome.desktop.wm.keybindings switch-applications-backward ['<Shift><Super>Tab']
org.gnome.desktop.wm.keybindings switch-windows ['<Alt>Tab']
org.gnome.desktop.wm.keybindings switch-windows-backward ['<Shift><Alt>Tab']
org.gnome.desktop.wm.keybindings unmaximize ['<Super>Down']
org.gnome.settings-daemon.plugins.media-keys home ['<Super>e']
org.gnome.settings-daemon.plugins.media-keys custom-keybindings ['/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0/', '/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom1/', '/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom2/']
org.gnome.settings-daemon.plugins.power power-button-action 'interactive'
org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type 'nothing'
org.gnome.settings-daemon.plugins.power sleep-inactive-battery-type 'suspend'
org.gtk.Settings.FileChooser sort-directories-first true
org.gtk.gtk4.Settings.FileChooser sort-directories-first true
org.gtk.gtk4.Settings.FileChooser show-hidden true
org.gnome.nautilus.preferences default-folder-viewer 'list-view'
org.gnome.nautilus.preferences show-delete-permanently true
org.gnome.shell.keybindings show-screenshot-ui ['Print', '<Shift><Super>s']
org.gnome.desktop.search-providers enabled ['io.github.kolunmi.Bazaar.desktop', 'org.gnome.Calculator.desktop']
org.gnome.Ptyxis audible-bell false
org.gnome.Ptyxis restore-session false
org.gnome.Ptyxis restore-window-size false
org.gnome.shell.extensions.dash-to-dock disable-overview-on-startup true
org.gnome.shell.extensions.dash-to-dock running-indicator-style 'DOTS'
org.gnome.shell.extensions.dash-to-dock apply-custom-theme true
org.gnome.shell.extensions.dash-to-dock customize-alphas true
org.gnome.shell.extensions.dash-to-dock min-alpha 0.5
org.gnome.shell.extensions.dash-to-dock custom-theme-shrink true
org.gnome.shell.extensions.dash-to-dock dash-max-icon-size 24
org.gnome.shell.extensions.dash-to-dock intellihide-mode 'ALL_WINDOWS'
org.gnome.shell.extensions.dash-to-dock require-pressure-to-show false
org.gnome.shell.extensions.dash-to-dock background-opacity 0.75
org.gnome.shell.extensions.blur-my-shell.popup blur false
org.gnome.shell.extensions.logo-menu menu-button-icon-image 1
org.gnome.shell.extensions.logo-menu symbolic-icon true
org.gnome.shell.extensions.logo-menu menu-button-terminal 'xdg-terminal-exec'
org.gnome.shell.extensions.logo-menu menu-button-software-center 'flatpak run io.github.kolunmi.Bazaar'
org.gnome.shell.extensions.logo-menu menu-button-system-monitor 'flatpak run io.missioncenter.MissionCenter'
org.gnome.shell.extensions.logo-menu menu-button-extensions-app 'com.mattjakeman.ExtensionManager.desktop'
DEFAULTS
# The three command shortcuts, from the compiled dconf distro database
# (relocatable schemas, so not in the override): path, key, expected value
while read -r shortcut key expected; do
    [[ -z "$shortcut" ]] && continue
    actual="$(XDG_CACHE_HOME=/tmp dconf read "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/$shortcut/$key" 2>&1 || true)"
    [[ "$actual" == "$expected" ]] || fail "shortcut $shortcut $key is ${actual:-unset}, expected $expected"
done <<'SHORTCUTS'
custom0 binding '<Control><Alt>t'
custom0 command 'xdg-terminal-exec'
custom1 binding '<Control><Alt>Return'
custom1 command 'xdg-terminal-exec'
custom2 binding '<Control><Shift>Escape'
custom2 command 'flatpak run io.missioncenter.MissionCenter'
SHORTCUTS
# The dconf system databases are rebuilt at every boot: an image update keeps
# a compiled database that was changed on the machine (the PC's Bluefin one,
# or one rebuilt by authselect), which would hide zest's keyfiles
require_enabled greatlem0n-dconf-update.service
grep -q '^ExecStart=/usr/bin/touch -c .*/etc/dconf/db/gdm\.d' \
    /usr/lib/systemd/system/greatlem0n-dconf-update.service 2>/dev/null ||
    fail "greatlem0n-dconf-update.service doesn't rebuild the login screen's database"
# The login screen never suspends on mains power (a server reached over RDP
# sits there), from system_files/etc/dconf/db/gdm.d/50-greatlem0n-power.
# On battery it keeps Fedora's default, so a laptop still sleeps
gdm_profile=/usr/share/dconf/profile/gdm
gdm_power=/org/gnome/settings-daemon/plugins/power
[[ "$(DCONF_PROFILE=$gdm_profile XDG_CACHE_HOME=/tmp dconf read "$gdm_power/sleep-inactive-ac-type" 2>&1)" == "'nothing'" ]] ||
    fail "the login screen still suspends on mains power"
[[ -z "$(DCONF_PROFILE=$gdm_profile XDG_CACHE_HOME=/tmp dconf read "$gdm_power/sleep-inactive-battery-type" 2>&1)" ]] ||
    fail "the login screen's battery suspend must stay Fedora's default"
# The login screen keeps Fedora's logo: the lemon picture there (tried
# 2026-12-07) showed at full size and covered the password prompt, so
# nothing of ours may set it
gdm_logo="$(DCONF_PROFILE=$gdm_profile XDG_CACHE_HOME=/tmp dconf read /org/gnome/login-screen/logo 2>&1 || true)"
[[ -z "$gdm_logo" ]] ||
    fail "the login screen's logo is set to $gdm_logo: it covered the password prompt (2026-12-07)"
# A mistyped key in an override must fail the build: glib-compile-schemas
# skips it and exits 0 unless --strict is given
grep -q 'glib-compile-schemas --strict' /ctx/build/build.sh 2>/dev/null ||
    fail "build/build.sh doesn't compile the GNOME schemas with --strict"
# Defaults only: users can change every one of them, so nothing of ours locks
if compgen -G '/etc/dconf/db/distro.d/locks/*greatlem0n*' >/dev/null; then
    fail "a greatlem0n dconf lock exists: zest's GNOME settings must stay defaults"
fi
# Ctrl+Shift+Esc and Logo Menu's System Monitor button open Mission Center,
# which installs on every machine (above) and stays in the full app list
grep -q '^\[Flatpak Preinstall io\.missioncenter\.MissionCenter\]' /usr/lib/greatlem0n-os/flatpaks/default.preinstall 2>/dev/null ||
    fail "Mission Center isn't in the full app list, but shortcuts open it"

###############################################################################
# --- Milestone 3: wallpaper (system_files/usr/share/backgrounds/greatlem0n-os/) ---
###############################################################################
# The maintainer's lemon logo, centered on solid green (the GNOME defaults
# above point the desktop and lock screen at it); listed in Settings >
# Appearance so it can be picked again after a change
require_file /usr/share/backgrounds/greatlem0n-os/two-thumbs-up-lemon.png \
    /usr/share/gnome-background-properties/greatlem0n-os.xml
grep -qF '/usr/share/backgrounds/greatlem0n-os/two-thumbs-up-lemon.png' \
    /usr/share/gnome-background-properties/greatlem0n-os.xml 2>/dev/null ||
    fail "greatlem0n-os.xml doesn't list the lemon wallpaper"

###############################################################################
# --- Milestone 3: fastfetch (system_files/etc/xdg/fastfetch/config.jsonc) ---
###############################################################################
# Fedora's logo instead of Silverblue's: the system-wide config's logo equals
# fastfetch's own Fedora logo
ff_logo="$(HOME=/tmp fastfetch -s none --pipe 2>&1 || true)"
ff_fedora="$(HOME=/tmp fastfetch -s none --pipe -c none -l fedora 2>&1 || true)"
[[ "$ff_logo" == "$ff_fedora" ]] || fail "fastfetch doesn't show Fedora's logo by default"
# ...in the maintainer's colours: green outline (slot 1), yellow "f" (slot 2)
ff_logo_colours="$(HOME=/tmp fastfetch -s none --pipe false 2>&1 || true)"
ff_fedora_colours="$(HOME=/tmp fastfetch -s none --pipe false -c none -l fedora --logo-color-1 '#7BD600' --logo-color-2 '#FFE600' 2>&1 || true)"
[[ "$ff_logo_colours" == "$ff_fedora_colours" ]] || fail "fastfetch's Fedora logo isn't green and yellow"
# The config loads (a JSON mistake prints an error and falls back) and its
# styled lines show: label, then the 󰑃 separator. Only modules that print
# something in a build container are checked.
ff_info="$(HOME=/tmp fastfetch --pipe -l none 2>&1 || true)"
grep -qiE 'error|unknown|invalid' <<<"$ff_info" && fail "fastfetch's config has an error: $(head -3 <<<"$ff_info" | tr '\n' ' ')"
for label in OS Kernel Uptime CPU Memory Shell; do
    grep -qE "^.*$label 󰑃 " <<<"$ff_info" || fail "fastfetch's styled $label line is missing"
done
# No Gamepad line (maintainer, 2026-12-06): not needed, and in the VM it
# lists QEMU's virtual pointer devices as gamepads
grep -q '"type": "gamepad"' /etc/xdg/fastfetch/config.jsonc && fail "fastfetch still has the Gamepad line"
# Every labelled line reads "icon, space,  (U+E0B5), space, label",
# like the rest (the added lines once had a plain space instead).
# Raw UTF-8 bytes: the build's C locale doesn't expand $'\u...'
ff_no_divider="$(grep '"key": ".*[[:alpha:]]' /etc/xdg/fastfetch/config.jsonc | grep -v $'. \xee\x82\xb5 [[:alpha:]]' || true)"
[[ -z "$ff_no_divider" ]] || fail "fastfetch lines without the  divider: $(tr -s ' \n' ' ' <<<"$ff_no_divider")"
# Green labels and yellow separators (maintainer, 2026-12-07: swapped)
grep -q '"keys": "#7BD600"' /etc/xdg/fastfetch/config.jsonc || fail "fastfetch's labels aren't green"
grep -q '"separator": "#FFE600"' /etc/xdg/fastfetch/config.jsonc || fail "fastfetch's separators aren't yellow"
# Theme, Icons, Font and Local IP lines from fastfetch's own default
# (maintainer, 2026-12-06). Looked for in the file: the first three print
# nothing without a desktop session
for module in theme icons font localip; do
    grep -q "\"type\": \"$module\"" /etc/xdg/fastfetch/config.jsonc || fail "fastfetch has no $module line"
done

###############################################################################
# --- Default editor (system_files/ default-editor.sh and .fish) ---
###############################################################################
# vim is the default, but an editor the user chose (environment, ~/.bashrc
# before profile.d, environment.d, a fish universal variable) wins
editor_home="$(mktemp -d)"
# shellcheck disable=SC2016 # the login shell expands EDITOR after reading its profile
[[ "$(env -u EDITOR HOME="$editor_home" bash -lc 'echo "$EDITOR"' 2>/dev/null || true)" == *vim ]] ||
    fail "bash's default EDITOR isn't vim"
[[ "$(EDITOR=nano HOME="$editor_home" bash -lc 'echo "$EDITOR"' 2>/dev/null || true)" == nano ]] ||
    fail "bash overrides the user's EDITOR"
HOME="$editor_home" fish -c 'set -Ux EDITOR nano' >/dev/null 2>&1 || true
# shellcheck disable=SC2016 # $EDITOR is fish's, expanded by fish
[[ "$(env -u EDITOR HOME="$editor_home" fish -c 'echo $EDITOR' 2>/dev/null || true)" == nano ]] ||
    fail "fish hides the user's universal EDITOR"
rm -rf "$editor_home"

###############################################################################
# --- Milestone 3: Ghostty (system_files/etc/skel/.config/ghostty/config, system_files/etc/xdg/xdg-terminals.list) ---
###############################################################################
# Ghostty is the default terminal (Ctrl+Alt+T, Ctrl+Alt+Enter and Logo Menu's
# Terminal item all run xdg-terminal-exec); Ptyxis stays as the fallback for
# when Ghostty can't start (it needs working OpenGL)
require_pkg ptyxis
[[ "$(HOME=/tmp XDG_CURRENT_DESKTOP=GNOME xdg-terminal-exec --print-id 2>&1)" == com.mitchellh.ghostty.desktop ]] ||
    fail "the default terminal isn't Ghostty"
# New users start with the maintainer's Ghostty settings (Ghostty reads only
# the user's own config, so it comes from /etc/skel). Ghostty must accept
# every line, and its theme and font must be in the image
ghostty_config=/etc/skel/.config/ghostty/config
require_file "$ghostty_config"
ghostty +validate-config --config-file="$ghostty_config" >/dev/null 2>&1 ||
    fail "Ghostty refuses $ghostty_config: $(ghostty +validate-config --config-file="$ghostty_config" 2>&1 | head -3 | tr '\n' ' ')"
ghostty_theme="$(sed -n 's/^theme = //p' "$ghostty_config" 2>/dev/null || true)"
[[ -n "$ghostty_theme" && -f "/usr/share/ghostty/themes/$ghostty_theme" ]] ||
    fail "Ghostty's theme '${ghostty_theme:-none}' isn't in the image"
grep -q 'JetBrains Mono' <<<"$(fc-list 2>/dev/null)" || fail "Ghostty's font, JetBrains Mono, isn't installed"

###############################################################################
# --- Staleness warning and firmware line (system_files/, chunk 4) ---
###############################################################################
# /usr/libexec/greatlem0n-update-check says so when updates stop or a
# downloaded one waits long for a reboot; a login notification
# (/etc/xdg/autostart) and a terminal line (/etc/profile.d) call it. Its tests
# (build/tests/update-check.sh) run here against the installed files,
# with made-up rpm-ostree output, so the image's own bash, jq and find are
# what's tested
[[ -x /usr/libexec/greatlem0n-update-check ]] || fail "not executable: /usr/libexec/greatlem0n-update-check"
require_file /etc/profile.d/greatlem0n-update-check.sh /etc/xdg/autostart/greatlem0n-update-check.desktop
grep -qx 'Exec=/usr/libexec/greatlem0n-update-check --notify' /etc/xdg/autostart/greatlem0n-update-check.desktop ||
    fail "the update-check autostart entry doesn't run the check with --notify"
update_check_out="$(bash /ctx/build/tests/update-check.sh /usr/libexec/greatlem0n-update-check \
    /etc/profile.d/greatlem0n-update-check.sh 2>&1)" ||
    fail "update-check tests failed: $(grep '^FAIL' <<<"$update_check_out" | tr '\n' ' ')"

# --- Firmware line (2026-12-17) ---
# The same check also says when firmware updates are available. It reads
# /run/motd.d/85-fwupd, which the fwupd daemon writes; fwupd-refresh.timer
# (build/60-services.sh) keeps fwupd's update list current. If a new fwupd
# stopped writing that file or reworded it, the line would go quiet without
# an error, so the build fails instead.
require_enabled fwupd-refresh.timer
if grep -qsiE '^[[:space:]]*UpdateMotd[[:space:]]*=[[:space:]]*false' /etc/fwupd/fwupd.conf; then
    fail "fwupd.conf turns UpdateMotd off; the firmware line needs /run/motd.d/85-fwupd"
fi
fwupd_engine=(/usr/lib64/fwupd-*/libfwupdengine.so)
for phrase in '%u devices have a firmware upgrade available.' '%u device has a firmware upgrade available.'; do
    grep -qaF "$phrase" "${fwupd_engine[@]}" 2>/dev/null ||
        fail "fwupd no longer writes '$phrase'; update firmware_line in /usr/libexec/greatlem0n-update-check"
done

###############################################################################
# Result
###############################################################################
set +x
if [[ "${#FAILURES[@]}" -gt 0 ]]; then
    echo "::error:: ${#FAILURES[@]} zest image check(s) failed:"
    printf '  - %s\n' "${FAILURES[@]}"
    exit 1
fi
echo "All zest image checks passed."
