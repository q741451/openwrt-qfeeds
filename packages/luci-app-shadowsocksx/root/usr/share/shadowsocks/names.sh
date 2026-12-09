#!/bin/sh
#
# Server names of /etc/init.d/shadowsocks, resolved through the WAN DNS
# servers listed in the resolv file (never through the zones).
#
#   names.sh lookup <name> <ipv4|ipv6> <resolv_file>
#       addresses of the name, one per line
#   names.sh watch <names_file> <resolv_file>
#       procd instance: re-resolves the names of <names_file> ("<server>
#       <name> <type> <address in use|->") and has procd reload the service
#       once one resolves for the first time or loses the address in use.
#       A failed lookup changes nothing.

CHECK=300   # all names have an address
RETRY=10    # some name has none yet (e.g. WAN not up at boot)

# Only "nslookup <name> <server>", the form every nslookup takes, and no
# reliance on its layout: the answer addresses are the words that are an
# address of the type as a whole (the server line carries its port, a name
# is no address), less the server itself. The exit status is no use: it
# fails when either the A or the AAAA lookup does.
lookup() { # name type resolv_file
	local ns re='[0-9]+(\.[0-9]+){3}'
	[ "$2" = ipv6 ] && re='[0-9A-Fa-f.]*:[0-9A-Fa-f.:]*:[0-9A-Fa-f.:]*'
	for ns in $(sed -n 's/^nameserver[[:space:]]*//p' "$3" 2>/dev/null); do
		nslookup $1 $ns 2>/dev/null | tr -s ' \t' '\n\n' | grep -xE "$re" | grep -vxF "$ns" && return 0
	done
	return 1
}

watch() { # names_file resolv_file
	local srv name type cur addrs delay
	trap 'kill $! 2>/dev/null; exit 0' INT TERM
	while :; do
		delay=$CHECK
		while read -r srv name type cur; do
			addrs=$(lookup $name $type "$2")
			[ "$cur" = - ] && delay=$RETRY
			[ -n "$addrs" ] || continue
			if [ "$cur" = - ] || ! echo "$addrs" | grep -qxF "$cur"; then
				logger -t shadowsocks -p notice "server $srv: $name is now $(echo $addrs), reloading"
				ubus call service event '{"type":"config.change","data":{"package":"shadowsocks"}}'
				# the reload restarts this watcher
				delay=$CHECK
				break
			fi
		done < "$1"
		sleep $delay &
		wait $!
	done
}

case "$1" in
	lookup) shift; lookup "$@" ;;
	watch) shift; watch "$@" ;;
esac
