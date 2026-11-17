#!/bin/sh
# Keeps one HAProxy server pointed at the endpoint of a WireGuard peer.
#
# WireGuard learns the peer's public address from every handshake (roaming),
# so `wg show <if> endpoints` is an authenticated, always current source for
# it. Whenever it differs from what HAProxy has, set it through the runtime
# API. No reload: `set server addr` is live and existing connections are
# untouched. The server starts disabled on a placeholder address; the first
# update also enables it. HAProxy only accepts an address of the same family
# as the one in the config, which is why the placeholder is an IPv4 address.
#
# Polls every INTERVAL_INIT seconds until HAProxy carries a real address, then
# every INTERVAL seconds to follow a roaming address. A HAProxy reload starts a
# worker that is back on the placeholder: SIGHUP (sent by systemd when HAProxy
# reloads) returns to the fast poll for BURST rounds, whatever the address
# reads as while the old worker still answers.

set -eu

SOCK=${HAPROXY_SOCKET:-/run/haproxy/admin.sock}
WG_INTERFACE=${WG_INTERFACE:?}
BACKEND=${HAPROXY_BACKEND:?}
SERVER=${HAPROXY_SERVER:?}
PORT=${HAPROXY_PORT:?}
INTERVAL=${INTERVAL:-10}
INTERVAL_INIT=${INTERVAL_INIT:-1}
BURST=${BURST:-15}

log() { printf 'endpoint: %s\n' "$*"; }

hap() { printf '%s\n' "$1" | socat -t 3 - "UNIX-CONNECT:$SOCK"; }

wg_endpoint() {
    # First peer only: a relay has exactly one peer.
    wg show "$WG_INTERFACE" endpoints 2>/dev/null \
        | awk 'NR==1 && $2 != "(none)" { sub(/:[0-9]+$/, "", $2); print $2 }'
}

haproxy_addr() {
    # "show servers state" columns: be_id be_name srv_id srv_name srv_addr ...
    hap "show servers state $BACKEND" 2>/dev/null \
        | awk -v s="$SERVER" '$4 == s { print $5 }'
}

burst=0
nap=
# The pending sleep is ended with the wait it belongs to, so none is left behind.
stop_nap() { [ -z "$nap" ] || kill "$nap" 2>/dev/null || true; }
trap 'burst=$BURST; stop_nap' HUP
trap 'stop_nap; exit 0' TERM INT

log "watching $WG_INTERFACE for $BACKEND/$SERVER, port $PORT, every ${INTERVAL_INIT}s until set, then every ${INTERVAL}s"
delay=$INTERVAL_INIT
while :; do
    if [ -S "$SOCK" ]; then
        ip=$(wg_endpoint || true)
        cur=$(haproxy_addr || true)
        if [ -n "$ip" ] && [ "$ip" != "$cur" ]; then
            if hap "set server $BACKEND/$SERVER addr $ip port $PORT" >/dev/null \
               && hap "set server $BACKEND/$SERVER state ready" >/dev/null; then
                log "$SERVER is now $ip (was ${cur:-unset})"
                cur=$ip
            else
                log "failed to set $ip on $BACKEND/$SERVER"
            fi
        fi
        # Placeholder gone (set here or already there): settle into the slow poll.
        # A missing or unreadable state keeps the fast poll, since the address is unknown.
        case "$cur" in
            ""|0.0.0.0) delay=$INTERVAL_INIT ;;
            *) delay=$INTERVAL ;;
        esac
    fi
    if [ "$burst" -gt 0 ]; then
        burst=$((burst - 1))
        delay=$INTERVAL_INIT
    fi
    # In the background, so a trapped signal ends the wait at once.
    sleep "$delay" &
    nap=$!
    wait "$nap" || true
done
