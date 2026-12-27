#!/bin/sh
# Minimal OpenWrt installer & updater for openwrt-qfeeds.
# Pure POSIX /bin/sh. All target settings come explicitly from the profile config.
set -eu

BASE_URL="${QFEEDS_BASE_URL:-__FEED_BASE_URL__}"
USIGN_KEY_ID="__USIGN_KEY_ID__"
MODE="install"; PRESET=""; CONFIG_SRC=""; DRY_RUN=0

usage() {
	cat <<'EOF'
Usage:
  wget -qO- __FEED_BASE_URL__/install.sh | sh -s -- -p <preset>      (e.g. DEF_MINI, 25_MINI, 25_MU300)
  wget -qO- __FEED_BASE_URL__/install.sh | sh -s -- -c <config|url>
  wget -qO- __FEED_BASE_URL__/install.sh | sh -s -- --repo-only -p <preset>
  wget -qO- __FEED_BASE_URL__/install.sh | sh -s -- --upgrade
Options: --dry-run
EOF
}

fetch() {
	if command -v wget >/dev/null 2>&1; then wget -qO "$2" "$1"
	elif command -v curl >/dev/null 2>&1; then curl -fsSL "$1" -o "$2"
	else uclient-fetch -qO "$2" "$1"; fi
}

run() { if [ "$DRY_RUN" -eq 1 ]; then printf '[dry-run] %s\n' "$*"; else "$@"; fi; }

is_installed() {
	if [ "$PM" = "apk" ]; then apk info -e "$1" >/dev/null 2>&1
	else opkg list-installed "$1" 2>/dev/null | grep -q "^${1} "; fi
}

# Build isolated opkg config pointing ONLY to qfeeds (avoids scanning /etc/opkg/*.conf)
make_opkg_qfeeds_conf() {
	mkdir -p "$TMP_DIR/opkg.d"
	qline="$(grep '^src/gz qfeeds ' /etc/opkg/customfeeds.conf 2>/dev/null | head -n 1 || true)"
	[ -n "$qline" ] || qline="src/gz qfeeds ${BASE_URL}/ipk/${ARCH_OP}"
	cat > "$TMP_DIR/opkg-qfeeds.conf" <<EOF
dest root /
dest ram /tmp
lists_dir ext /var/opkg-lists
option overlay_root /overlay
$qline
EOF
	if grep -q '^[[:space:]]*option[[:space:]]\+check_signature' /etc/opkg.conf 2>/dev/null; then
		printf 'option check_signature\n' >> "$TMP_DIR/opkg-qfeeds.conf"
	fi
}

opkg_qfeeds() { run env OPKG_CONF_DIR="$TMP_DIR/opkg.d" opkg -f "$TMP_DIR/opkg-qfeeds.conf" "$@"; }

while [ $# -gt 0 ]; do
	case "$1" in
		--repo-only) MODE="repo-only"; shift ;;
		--upgrade)   MODE="upgrade"; shift ;;
		-p|--preset) PRESET="$2"; shift 2 ;;
		-c|--config) CONFIG_SRC="$2"; shift 2 ;;
		--dry-run)   DRY_RUN=1; shift ;;
		-h|--help)   usage; exit 0 ;;
		*) echo "ERROR: unknown argument: $1" >&2; usage >&2; exit 1 ;;
	esac
done

case "$BASE_URL" in
	__*|'') echo "ERROR: BASE_URL not set; pass QFEEDS_BASE_URL=https://... or use CI-published install.sh" >&2; exit 1 ;;
esac

TMP_DIR="$(mktemp -d /tmp/qfeeds.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

# Upgrade-only mode: isolated to qfeeds only (never hangs on official feeds)
if [ "$MODE" = "upgrade" ]; then
	if command -v apk >/dev/null 2>&1; then PM="apk"; else PM="opkg"; fi
	if [ "$PM" = "apk" ]; then
		run apk --repositories-file /etc/apk/repositories.d/qfeeds.list update
	else
		ARCH_OP=""; make_opkg_qfeeds_conf
		opkg_qfeeds update
	fi
	fetch "${BASE_URL}/packages.txt" "$TMP_DIR/packages.txt"
	TO_UPGRADE=""
	while IFS= read -r p || [ -n "$p" ]; do
		[ -n "$p" ] || continue
		if is_installed "$p"; then TO_UPGRADE="${TO_UPGRADE:+$TO_UPGRADE }$p"; fi
	done < "$TMP_DIR/packages.txt"
	if [ -z "$TO_UPGRADE" ]; then echo "==> No qfeeds packages installed."; exit 0; fi
	echo "==> Upgrading: $TO_UPGRADE"
	if [ "$PM" = "apk" ]; then
		run apk --repositories-file /etc/apk/repositories.d/qfeeds.list add -u $TO_UPGRADE
	else
		mkdir -p "$TMP_DIR/cache"
		opkg_qfeeds --cache "$TMP_DIR/cache" --download-only upgrade $TO_UPGRADE
		opkg_qfeeds --cache "$TMP_DIR/cache" upgrade $TO_UPGRADE
	fi
	exit 0
fi

# Load explicit profile config (-p <preset> or -c <file|url>)
if [ -n "$PRESET" ]; then
	CFG="$TMP_DIR/$PRESET"
	fetch "${BASE_URL}/profiles/${PRESET}" "$CFG"
elif [ -n "$CONFIG_SRC" ]; then
	case "$CONFIG_SRC" in
		http://*|https://*) CFG="$TMP_DIR/config"; fetch "$CONFIG_SRC" "$CFG" ;;
		*) CFG="$CONFIG_SRC" ;;
	esac
else
	echo "ERROR: specify -p <preset>, -c <config>, or --upgrade" >&2; usage >&2; exit 1
fi

ARCH_OP=""; PACKAGE_VERSION=""; OFFICIAL_FEED=2; CPKG_MACROS=""; EXTRA_PKGS=""
. "$CFG"
if [ -z "$ARCH_OP" ] || [ -z "$PACKAGE_VERSION" ]; then
	[ -r /etc/openwrt_release ] && . /etc/openwrt_release
	[ -n "$ARCH_OP" ] || ARCH_OP="${DISTRIB_ARCH:-}"
	if [ -z "$PACKAGE_VERSION" ]; then
		case "${DISTRIB_RELEASE:-}" in
			[0-9][0-9].*) PACKAGE_VERSION="${DISTRIB_RELEASE%%.*}" ;;
		esac
	fi
fi
if [ -z "$ARCH_OP" ] || [ -z "$PACKAGE_VERSION" ]; then
	echo "ERROR: ARCH_OP and PACKAGE_VERSION are required (auto-detect failed)" >&2; exit 1
fi
if [ "$PACKAGE_VERSION" -ge 25 ]; then PM="apk"; else PM="opkg"; fi
echo "==> Profile: pm=$PM arch=$ARCH_OP ver=$PACKAGE_VERSION feed=$OFFICIAL_FEED mode=$MODE"

# Configure qfeeds signing key & feed (persisted across sysupgrade)
persist() {
	if [ "$DRY_RUN" -eq 1 ]; then return 0; fi
	grep -qxF "$1" /etc/sysupgrade.conf 2>/dev/null || echo "$1" >> /etc/sysupgrade.conf
}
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

# When OFFICIAL_FEED=0, isolate package manager to qfeeds only (no official feed hangs)
if [ "$OFFICIAL_FEED" -eq 0 ]; then
	if [ "$PM" = "apk" ]; then
		run apk --repositories-file /etc/apk/repositories.d/qfeeds.list update
	else
		make_opkg_qfeeds_conf
		opkg_qfeeds update
	fi
else
	run "$PM" update || echo "WARN: $PM update had unreachable feeds; continuing..."
fi
if [ "$MODE" = "repo-only" ]; then exit 0; fi

# Resolve package list via resolve.sh and apply
RESOLVE="${QFEEDS_RESOLVE:-$TMP_DIR/resolve.sh}"
if [ ! -f "$RESOLVE" ]; then fetch "${BASE_URL}/resolve.sh" "$RESOLVE"; fi
set -- --ver "$PACKAGE_VERSION" --feed "$OFFICIAL_FEED" --format list
if [ -n "$EXTRA_PKGS" ]; then set -- "$@" --extra "$EXTRA_PKGS"; fi
if [ -n "$CPKG_MACROS" ]; then set -- "$@" "$CPKG_MACROS"; fi
PKG_LIST="$(sh "$RESOLVE" "$@")"

DELS=""; ADDS=""
for p in $PKG_LIST; do
	case "$p" in -*) DELS="${DELS:+$DELS }${p#-}" ;; *) ADDS="${ADDS:+$ADDS }$p" ;; esac
done

for d in $DELS; do
	is_installed "$d" || continue
	if [ "$d" = "dnsmasq" ] && [ -f /etc/config/dhcp ] && [ ! -f /root/dhcp.pre-qfeeds ]; then
		run cp /etc/config/dhcp /root/dhcp.pre-qfeeds
	fi
	if [ "$PM" = "apk" ]; then run apk del "$d"; else run opkg remove "$d"; fi
done

if [ -n "$ADDS" ]; then
	echo "==> Installing: $ADDS"
	if [ "$PM" = "apk" ]; then
		if [ "$OFFICIAL_FEED" -eq 0 ]; then
			run apk --repositories-file /etc/apk/repositories.d/qfeeds.list add $ADDS
		else
			run apk add $ADDS
		fi
	else
		if [ "$OFFICIAL_FEED" -eq 0 ]; then
			opkg_qfeeds install $ADDS
		else
			run opkg install $ADDS
		fi
	fi
fi

case " $ADDS " in *" shadowsocksx-libev "*) if [ -x /etc/init.d/shadowsocks ]; then run /etc/init.d/shadowsocks enable; fi ;; esac
echo "==> Done."
