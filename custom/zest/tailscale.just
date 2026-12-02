# Advertise this machine as a Tailscale exit node, or stop (enable|disable)
[group('Tailscale')]
tailscale-exit-node action:
    #!/usr/bin/bash
    set -euo pipefail
    case "{{ action }}" in
        enable)
            sudo tailscale set --advertise-exit-node
            sudo firewall-cmd --permanent --add-masquerade
            sudo firewall-cmd --reload
            # UDP GRO forwarding speeds up forwarded traffic (not persistent)
            IFACE=$(ip route show default | awk '/default/ {print $5}' | head -1)
            [ -n "$IFACE" ] && sudo ethtool -K "$IFACE" rx-udp-gro-forwarding on
            echo "Exit node enabled. Approve this device at: https://login.tailscale.com/admin/machines"
            ;;
        disable)
            sudo tailscale set --advertise-exit-node=false
            sudo firewall-cmd --permanent --remove-masquerade
            sudo firewall-cmd --reload
            echo "Exit node disabled."
            ;;
        *)
            echo "Usage: zest tailscale-exit-node enable|disable" >&2
            exit 1
            ;;
    esac
