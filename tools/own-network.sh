#!/bin/sh
# Run a command in a network of its own, with only loopback. Nothing it sends leaves this server, and no
# other program reaches its ports. A service on this server sends a plain GET to every new loopback port,
# and a Flutter test run that gets one fails with "Invalid WebSocket upgrade request".
exec unshare -rn sh -c 'ip link set lo up; exec "$@"' sh "$@"
