#!/bin/sh
# End-to-end check of the connection backend with a real OpenVPN and no root:
#   unshare -Urn sh scripts/e2e-userns.sh
# Inside the user+net namespace there is no network, so the tunnel never comes up,
# but the whole path runs: launch, management socket, state, disconnect, cleanup.
# Needs ovpngate-ctl installed (./install.sh) and a cached server list
# (ovpngate-ctl servers).
set -u

[ "$(id -u)" = 0 ] || { echo "run it as: unshare -Urn sh $0" >&2; exit 2; }
ip link set lo up
CTL=${CTL:-$HOME/.local/bin/ovpngate-ctl}
IP=$($CTL servers --cached | python3 -c "import sys,json;print(json.load(sys.stdin)['servers'][0]['ip'])") || exit 1
DIR=$XDG_RUNTIME_DIR/ovpngate
fail=0
check() { # description, command that must succeed
    if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi
}

echo "target $IP"
check "connect is accepted" "$CTL connect $IP | grep -q '\"ok\":true'"
sleep 3
check "state is reported through the management socket" "$CTL status | grep -q '\"detail\"'"
check "session files exist" "[ -S $DIR/mgmt.sock ] && [ -f $DIR/session.json ]"
check "disconnect is accepted" "$CTL disconnect | grep -q '\"ok\":true'"
sleep 3
check "status is disconnected afterwards" "$CTL status | grep -q '\"state\":\"disconnected\"'"
check "session files are cleaned up" "[ ! -e $DIR ]"
exit $fail
