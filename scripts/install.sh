#!/bin/sh
# Minimal OpenWrt installer & updater for https://op.oooe.top/ (openwrt-qfeeds).
# Pure POSIX /bin/sh. All target settings come explicitly from the profile config.
set -eu

BASE_URL="${QFEEDS_BASE_URL:-https://op.oooe.top}"
USIGN_KEY_ID="8ecefce8e3a52868"

MODE="install"
PRESET=""
CONFIG_SRC=""
DRY_RUN=0
RESOLVE_LOCAL=""

usage() {
	cat <<'EOF'
Usage:
  wget -qO- https://op.oooe.top/install.sh | sh -s -- -p <preset>      (e.g. mu300)
  wget -qO- https://op.oooe.top/install.sh | sh -s -- -c <config|url>
  wget -qO- https://op.oooe.top/install.sh | sh -s -- --repo-only -p <preset>
  wget -qO- https://op.oooe.top/install.sh | sh -s -- --upgrade
Options: --dry-run, --base-url URL, --resolve PATH
EOF
}

fetch() {
	if command -v wget >/dev/null 2>&1; then wget -qO "$2" "$1"
	elif command -v curl >/dev/null 2>&1; then curl -fsSL "$1" -o "$2"
	else uclient-fetch -qO "$2" "$1"; fi
}

run() {
	if [ "$DRY_RUN" -eq 1 ]; then printf '[dry-run] %s\n' "$*"; else "$@"; fi
}

while [ $# -gt 0 ]; do
	case "$1" in
		--repo-only) MODE="repo-only"; shift ;;
		--upgrade)   MODE="upgrade"; shift ;;
		-p|--preset) PRESET="$2"; shift 2 ;;
		-c|--config) CONFIG_SRC="$2"; shift 2 ;;
		--dry-run)   DRY_RUN=1; shift ;;
		--base-url)  BASE_URL="$2"; shift 2 ;;
		--resolve)   RESOLVE_LOCAL="$2"; shift 2 ;;
		-h|--help)   usage; exit 0 ;;
		*) echo "ERROR: unknown argument: $1" >&2; usage >&2; exit 1 ;;
	esac
done

TMP_DIR="$(mktemp -d /tmp/qfeeds.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

# Upgrade-only mode: no config needed; upgrade ONLY already-installed op.oooe.top packages
if [ "$MODE" = "upgrade" ]; then
	if command -v apk >/dev/null 2>&1; then PM="apk"; else PM="opkg"; fi
	run "$PM" update || echo "WARN: $PM update had unreachable feeds; continuing..."
	fetch "${BASE_URL}/packages.txt" "$TMP_DIR/packages.txt"
	TO_UPGRADE=""
	while IFS= read -r p || [ -n "$p" ]; do
		[ -n "$p" ] || continue
		if [ "$PM" = "apk" ]; then
			if apk info -e "$p" >/dev/null 2>&1; then TO_UPGRADE="${TO_UPGRADE:+$TO_UPGRADE }$p"; fi
		else
			if opkg list-installed "$p" 2>/dev/null | grep -q "^${p} "; then TO_UPGRADE="${TO_UPGRADE:+$TO_UPGRADE }$p"; fi
		fi
	done < "$TMP_DIR/packages.txt"
	[ -n "$TO_UPGRADE" ] || { echo "==> No qfeeds packages installed."; exit 0; }
	echo "==> Upgrading: $TO_UPGRADE"
	if [ "$PM" = "apk" ]; then run apk add -u $TO_UPGRADE; else run opkg upgrade $TO_UPGRADE; fi
	exit 0
fi

# Load explicit config (-p <preset> or -c <file|url>)
if [ -n "$PRESET" ]; then
	CFG="$TMP_DIR/${PRESET}.conf"
	fetch "${BASE_URL}/profiles/${PRESET}.conf" "$CFG"
elif [ -n "$CONFIG_SRC" ]; then
	case "$CONFIG_SRC" in
		http://*|https://*) CFG="$TMP_DIR/config.conf"; fetch "$CONFIG_SRC" "$CFG" ;;
		*) CFG="$CONFIG_SRC" ;;
	esac
else
	echo "ERROR: specify -p <preset>, -c <config>, or --upgrade" >&2; usage >&2; exit 1
fi

ARCH_OP=""; PACKAGE_VERSION=""; HAS_KMOD=1; CPKG_MACROS=""; EXTRA_PKGS=""
. "$CFG"
[ -n "$ARCH_OP" ] && [ -n "$PACKAGE_VERSION" ] || { echo "ERROR: ARCH_OP and PACKAGE_VERSION are required in config" >&2; exit 1; }
if [ "$PACKAGE_VERSION" -ge 25 ]; then PM="apk"; else PM="opkg"; fi
echo "==> Profile: pm=$PM arch=$ARCH_OP ver=$PACKAGE_VERSION kmod=$HAS_KMOD mode=$MODE"

# Configure op.oooe.top signing key & feed (persisted across sysupgrade)
persist() { [ "$DRY_RUN" -eq 1 ] && return 0; grep -qxF "$1" /etc/sysupgrade.conf 2>/dev/null || echo "$1" >> /etc/sysupgrade.conf; }
if [ "$PM" = "apk" ]; then
	KEY="/etc/apk/keys/qfeeds.pem"; REPO="/etc/apk/repositories.d/qfeeds.list"
	URL="${BASE_URL}/apk/${ARCH_OP}/packages.adb"
	if [ "$DRY_RUN" -eq 1 ]; then echo "[dry-run] repo -> $URL"; else
		mkdir -p /etc/apk/keys /etc/apk/repositories.d
		[ -s "$KEY" ] || fetch "${BASE_URL}/keys/qfeeds.pem" "$KEY"
		printf '%s\n' "$URL" > "$REPO"; persist "$KEY"; persist "$REPO"
	fi
else
	KEY="/etc/opkg/keys/${USIGN_KEY_ID}"; REPO="/etc/opkg/customfeeds.conf"
	LINE="src/gz qfeeds ${BASE_URL}/ipk/${ARCH_OP}"
	if [ "$DRY_RUN" -eq 1 ]; then echo "[dry-run] repo -> $LINE"; else
		mkdir -p /etc/opkg/keys
		[ -s "$KEY" ] || fetch "${BASE_URL}/keys/${USIGN_KEY_ID}" "$KEY"
		touch "$REPO"
		if grep -q '^src/gz qfeeds ' "$REPO" 2>/dev/null; then sed -i "s|^src/gz qfeeds .*|$LINE|" "$REPO"
		else printf '%s\n' "$LINE" >> "$REPO"; fi
		persist "$KEY"; persist "$REPO"
	fi
fi
run "$PM" update || echo "WARN: $PM update had unreachable feeds; continuing..."
[ "$MODE" = "repo-only" ] && exit 0

# Resolve package list via resolve.sh
if [ -n "$RESOLVE_LOCAL" ]; then RESOLVE="$RESOLVE_LOCAL"
elif [ -f "$(dirname "$0")/../profiles/resolve.sh" ]; then RESOLVE="$(dirname "$0")/../profiles/resolve.sh"
else RESOLVE="$TMP_DIR/resolve.sh"; fetch "${BASE_URL}/resolve.sh" "$RESOLVE"; fi

set -- --ver "$PACKAGE_VERSION" --kmod "$HAS_KMOD" --format list
if [ -n "$EXTRA_PKGS" ]; then set -- "$@" --extra "$EXTRA_PKGS"; fi
if [ -n "$CPKG_MACROS" ]; then set -- "$@" "$CPKG_MACROS"; fi
PKG_LIST="$(sh "$RESOLVE" "$@")"

DELS=""; ADDS=""
for p in $PKG_LIST; do
	case "$p" in -*) DELS="${DELS:+$DELS }${p#-}" ;; *) ADDS="${ADDS:+$ADDS }$p" ;; esac
done

for d in $DELS; do
	if [ "$PM" = "apk" ]; then apk info -e "$d" >/dev/null 2>&1 || continue
	else opkg list-installed "$d" 2>/dev/null | grep -q "^${d} " || continue; fi
	if [ "$d" = "dnsmasq" ] && [ -f /etc/config/dhcp ] && [ ! -f /root/dhcp.pre-qfeeds ]; then
		run cp /etc/config/dhcp /root/dhcp.pre-qfeeds
	fi
	if [ "$PM" = "apk" ]; then run apk del "$d"; else run opkg remove "$d"; fi
done

if [ -n "$ADDS" ]; then
	echo "==> Installing: $ADDS"
	if [ "$PM" = "apk" ]; then run apk add -u $ADDS; else run opkg install $ADDS; fi
fi

case " $ADDS " in *" shadowsocksx-libev "*) if [ -x /etc/init.d/shadowsocks ]; then run /etc/init.d/shadowsocks enable; fi ;; esac
echo "==> Done."
