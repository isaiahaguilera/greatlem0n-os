#!/usr/bin/bash
###############################################################################
# Tests for the staleness warning (CI chunk 4) and the firmware line
###############################################################################
# Checks /usr/libexec/greatlem0n-update-check (system_files/usr/libexec/)
# and, when given, its terminal hook /etc/profile.d/greatlem0n-update-check.sh
# against made-up `rpm-ostree status --json` output, so nothing waits a week,
# and made-up copies of fwupd's message file (/run/motd.d/85-fwupd).
#
# Usage: update-check.sh SCRIPT [HOOK]
#   On the PC: bash build/tests/update-check.sh \
#     system_files/usr/libexec/greatlem0n-update-check \
#     system_files/etc/profile.d/greatlem0n-update-check.sh
#   In every image build: build/99-checks.sh, "Staleness warning".
# Prints PASS/FAIL per test; exits 1 and lists the failures if any fail.
# Not installed in the image (build/ is only mounted during the build).
###############################################################################
set -u

SCRIPT=${1:?usage: update-check.sh SCRIPT [HOOK]}
HOOK=${2-}
NOW=1800000000
DAY=86400
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
FAILED=()
# No fwupd message file unless a test writes one, so the machine's own
# /run/motd.d/85-fwupd never leaks into a result
export GREATLEM0N_FWUPD_MOTD="$TMP/no-motd"

# The exact messages (plan: docs/superpowers/plans/2026-12-09-ci-chunk-4.md)
msg_off() { echo "greatlem0n-os: automatic updates are off, and the system image is $1 days old. 'zest toggle-updates' turns them back on."; }
msg_stopped() { echo "greatlem0n-os: system updates seem to have stopped. The newest system image is $1 days old. Check: systemctl status greatlem0n-update-system"; }
msg_reboot() { echo "greatlem0n-os: an update is downloaded and waiting. Reboot when convenient (the running image is $1 days old)."; }
msg_fw() { echo "greatlem0n-os: firmware updates are available for $1. List them: fwupdmgr get-updates. Install: fwupdmgr update"; }

# fwupd's own wording (libfwupdengine, fwupd 2.1): what its daemon writes to
# /run/motd.d/85-fwupd when metadata or devices change. The real file starts
# with a blank line (seen on the PC, 2026-12-17), so these do too.
fwupd_many="
3 devices have a firmware upgrade available.
Run \`fwupdmgr get-upgrades\` for more information."
fwupd_one="
1 device has a firmware upgrade available.
Run \`fwupdmgr get-upgrades\` for more information."

# status FILE DEPLOYMENT... : writes a status file; each DEPLOYMENT is
# KIND:AGE_IN_DAYS, KIND being booted, staged or rollback; a negative age is
# in the future
status() {
    local file=$1 kind age items=()
    shift
    for d in "$@"; do
        kind=${d%%:*} age=${d#*:}
        items+=("{\"booted\": $([ "$kind" = booted ] && echo true || echo false),
                 \"staged\": $([ "$kind" = staged ] && echo true || echo false),
                 \"timestamp\": $((NOW - age * DAY))}")
    done
    (IFS=,; echo "{\"deployments\": [${items[*]}]}") > "$file"
}

# expect NAME EXPECTED ACTUAL RC
expect() {
    if [ "$3" = "$2" ] && [ "$4" -eq 0 ]; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"
        echo "  expected: '$2' (exit 0)"
        echo "  got:      '$3' (exit $4)"
        FAILED+=("$1")
    fi
}

# A stand-in systemctl for every run, so the tests don't depend on the
# machine's own units: STUB_UPDATE=running says the system update is
# running, STUB_UPDATE=queued that its start is waiting (as at boot, before
# the network is up); anything else, that it's idle
mkdir "$TMP/stub"
cat > "$TMP/stub/systemctl" <<'EOF'
#!/usr/bin/bash
case "$*:${STUB_UPDATE-}" in
    show*:running) echo activating ;;
    show*) echo inactive ;;
    list-jobs*:queued) echo "42 greatlem0n-update-system.service start waiting" ;;
esac
EOF
chmod +x "$TMP/stub/systemctl"
PATH="$TMP/stub:$PATH"

# check NAME EXPECTED DEPLOYMENT... : runs the script on a status file
check() {
    local name=$1 want=$2 out rc
    shift 2
    status "$TMP/$name.json" "$@"
    out=$(GREATLEM0N_STATUS_JSON="$TMP/$name.json" GREATLEM0N_NOW=$NOW \
        GREATLEM0N_UPDATES_OFF_MARKER="$TMP/no-marker" "$SCRIPT" 2>&1)
    rc=$?
    expect "$name" "$want" "$out" "$rc"
}

# --- The script --------------------------------------------------------------
check fresh "" booted:1
check boundary_7_days "" booted:7
check stale "$(msg_stopped 8)" booted:8
check reboot_waiting "$(msg_reboot 15)" booted:15 staged:1
check reboot_not_yet "" booted:10 staged:1
check rollback_ignored "$(msg_stopped 8)" booted:8 rollback:1
check future_timestamp "" booted:-2
# The system update is running or about to (a PC switched on after a week
# off catches up at boot): no "stopped" line while it does its job
STUB_UPDATE=running check stale_while_updating "" booted:8
STUB_UPDATE=queued check stale_update_queued "" booted:8

# updates switched off with `zest toggle-updates` (the marker file exists)
status "$TMP/off.json" booted:8
touch "$TMP/marker"
out=$(GREATLEM0N_STATUS_JSON="$TMP/off.json" GREATLEM0N_NOW=$NOW \
    GREATLEM0N_UPDATES_OFF_MARKER="$TMP/marker" "$SCRIPT" 2>&1)
expect stale_updates_off "$(msg_off 8)" "$out" $?

# broken input: no output, exit 0, never an error on a login or terminal
out=$(GREATLEM0N_STATUS_JSON="$TMP/does-not-exist.json" GREATLEM0N_NOW=$NOW "$SCRIPT" 2>&1)
expect missing_status "" "$out" $?
echo "not json" > "$TMP/bad.json"
out=$(GREATLEM0N_STATUS_JSON="$TMP/bad.json" GREATLEM0N_NOW=$NOW "$SCRIPT" 2>&1)
expect bad_json "" "$out" $?
# No rpm-ostree on PATH, only the tools the script may use besides it
mkdir "$TMP/bin"
for tool in jq date timeout cat; do
    ln -s "$(command -v "$tool")" "$TMP/bin/$tool"
done
out=$(PATH="$TMP/bin" GREATLEM0N_NOW=$NOW "$SCRIPT" 2>&1)
expect no_rpm_ostree "" "$out" $?

# --notify: a stub notification command records what it was given
cat > "$TMP/notify" <<EOF
#!/usr/bin/bash
printf '%s\n' "\$@" >> "$TMP/notified"
EOF
chmod +x "$TMP/notify"
GREATLEM0N_STATUS_JSON="$TMP/stale.json" GREATLEM0N_NOW=$NOW GREATLEM0N_NOTIFY_CMD="$TMP/notify" \
    GREATLEM0N_UPDATES_OFF_MARKER="$TMP/no-marker" "$SCRIPT" --notify >/dev/null 2>&1
rc=$?
expect notify_sends "--app-name=greatlem0n-os
System updates
$(msg_stopped 8)" "$(cat "$TMP/notified" 2>/dev/null)" $rc
rm -f "$TMP/notified"
GREATLEM0N_STATUS_JSON="$TMP/fresh.json" GREATLEM0N_NOW=$NOW GREATLEM0N_NOTIFY_CMD="$TMP/notify" \
    "$SCRIPT" --notify >/dev/null 2>&1
rc=$?
expect notify_quiet "no call" "$([ -e "$TMP/notified" ] && echo called || echo "no call")" $rc

# --- The firmware line --------------------------------------------------------
# fwcheck NAME EXPECTED MOTD_TEXT DEPLOYMENT... : like check, with fwupd's
# message file holding MOTD_TEXT
fwcheck() {
    local name=$1 want=$2 out rc
    printf '%s\n' "$3" > "$TMP/$name.motd"
    shift 3
    status "$TMP/$name.json" "$@"
    out=$(GREATLEM0N_STATUS_JSON="$TMP/$name.json" GREATLEM0N_NOW=$NOW \
        GREATLEM0N_UPDATES_OFF_MARKER="$TMP/no-marker" \
        GREATLEM0N_FWUPD_MOTD="$TMP/$name.motd" "$SCRIPT" 2>&1)
    rc=$?
    expect "$name" "$want" "$out" "$rc"
}
fwcheck fw_many "$(msg_fw "3 devices")" "$fwupd_many" booted:1
fwcheck fw_one "$(msg_fw "1 device")" "$fwupd_one" booted:1
# both lines: the system image first
fwcheck fw_and_stale "$(msg_stopped 8)
$(msg_fw "3 devices")" "$fwupd_many" booted:8
# fwupd's other notes (old metadata, say) and an empty file: no line
fwcheck fw_other_text "" "Firmware metadata has not been updated for 30 days and may not be up to date." booted:1
fwcheck fw_empty_file "" "" booted:1
fwcheck fw_zero "" "0 devices have a firmware upgrade available." booted:1
# the firmware line doesn't depend on the system image check
STUB_UPDATE=running fwcheck fw_while_updating "$(msg_fw "3 devices")" "$fwupd_many" booted:8
printf '%s\n' "$fwupd_many" > "$TMP/fw.motd"
out=$(GREATLEM0N_STATUS_JSON="$TMP/bad.json" GREATLEM0N_NOW=$NOW \
    GREATLEM0N_FWUPD_MOTD="$TMP/fw.motd" "$SCRIPT" 2>&1)
expect fw_bad_status "$(msg_fw "3 devices")" "$out" $?
out=$(PATH="$TMP/bin" GREATLEM0N_NOW=$NOW GREATLEM0N_FWUPD_MOTD="$TMP/fw.motd" "$SCRIPT" 2>&1)
expect fw_no_rpm_ostree "$(msg_fw "3 devices")" "$out" $?
# a file the user can't read: no line, no error
cp "$TMP/fw.motd" "$TMP/locked.motd"; chmod 000 "$TMP/locked.motd"
if [ -r "$TMP/locked.motd" ]; then
    echo "SKIP: fw_unreadable (running as root, the file stays readable)"
else
    out=$(GREATLEM0N_STATUS_JSON="$TMP/fresh.json" GREATLEM0N_NOW=$NOW \
        GREATLEM0N_FWUPD_MOTD="$TMP/locked.motd" "$SCRIPT" 2>&1)
    expect fw_unreadable "" "$out" $?
fi

# --notify with both lines: one notification each, with its own title
rm -f "$TMP/notified"
GREATLEM0N_STATUS_JSON="$TMP/stale.json" GREATLEM0N_NOW=$NOW GREATLEM0N_NOTIFY_CMD="$TMP/notify" \
    GREATLEM0N_UPDATES_OFF_MARKER="$TMP/no-marker" GREATLEM0N_FWUPD_MOTD="$TMP/fw.motd" \
    "$SCRIPT" --notify >/dev/null 2>&1
rc=$?
expect notify_both "--app-name=greatlem0n-os
System updates
$(msg_stopped 8)
--app-name=greatlem0n-os
Firmware updates
$(msg_fw "3 devices")" "$(cat "$TMP/notified" 2>/dev/null)" $rc

# --- The terminal hook -------------------------------------------------------
if [ -n "$HOOK" ]; then
    # Each run gets the stale status, a session folder, this SCRIPT and an
    # ordinary user's ID (the image build runs as root, which the hook skips
    # on purpose; hook_root sets 0 itself). --norc/--noprofile keep the
    # tester's own shell setup out of it.
    mkdir "$TMP/run"
    hook_env=(env GREATLEM0N_UID=1000 GREATLEM0N_UPDATE_CHECK="$SCRIPT" XDG_RUNTIME_DIR="$TMP/run"
        GREATLEM0N_STATUS_JSON="$TMP/stale.json" "GREATLEM0N_NOW=$NOW"
        GREATLEM0N_UPDATES_OFF_MARKER="$TMP/no-marker")
    # in_terminal: an interactive bash on a pseudo-terminal (like a terminal
    # window) sources HOOK and exits; prints everything the terminal showed
    cat > "$TMP/in-terminal.py" <<'EOF'
import os, pty, select, sys
pid, fd = pty.fork()
if pid == 0:
    os.execvp("bash", ["bash", "--norc", "--noprofile", "-i"])
os.write(fd, ("PS1=; . '%s'; exit\n" % sys.argv[1]).encode())
out = b""
while select.select([fd], [], [], 20)[0]:
    try:
        data = os.read(fd, 4096)
    except OSError:
        break
    if not data:
        break
    out += data
os.waitpid(pid, 0)
sys.stdout.write(out.decode(errors="replace"))
EOF
    # shows NAME WANT ENV... : WANT is "line" if the stopped message must show
    shows() {
        local name=$1 want=$2 out got=none
        shift 2
        out=$("${hook_env[@]}" "$@" python3 -I "$TMP/in-terminal.py" "$HOOK" 2>/dev/null)
        grep -qF "$(msg_stopped 8)" <<<"$out" && got=line
        expect "$name" "$want" "$got" 0
    }

    out=$("${hook_env[@]}" bash --norc --noprofile -c ". '$HOOK'" 2>&1)
    expect hook_silent_noninteractive "" "$out" $?

    # `bash -ic 'cmd'` (editors reading the environment) runs a command: no line
    out=$("${hook_env[@]}" bash --norc --noprofile -i -c ". '$HOOK'" 2>/dev/null)
    expect hook_bash_ic_silent "" "$out" $?

    shows hook_root none GREATLEM0N_UID=0
    shows hook_interactive line

    # The second terminal reuses the first one's result: with the status
    # file gone, only the cache can still give the line
    rm -f "$TMP/stale.json"
    shows hook_cached line
fi

# --- Result ------------------------------------------------------------------
if [ "${#FAILED[@]}" -gt 0 ]; then
    echo "update-check tests failed: ${FAILED[*]}"
    exit 1
fi
echo "All update-check tests passed."
