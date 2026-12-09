#!/bin/sh
# Universal OpenWrt installer & updater for https://op.oooe.top/ (openwrt-qfeeds).
# Pure POSIX /bin/sh: auto-detects apk/opkg, CPU architecture, and OpenWrt version.
set -eu

BASE_URL="${QFEEDS_BASE_URL:-https://op.oooe.top}"
USIGN_KEY_ID="8ecefce8e3a52868"

MODE="install"
PRESET=""
CONFIG_SRC=""
KMOD_OVERRIDE=""
EXTRA_OVERRIDE=""
MACROS=""
DRY_RUN=0
RESOLVE_LOCAL=""

usage() {
	cat <<'EOF'
Universal OpenWrt installer & updater for https://op.oooe.top/ (openwrt-qfeeds).
Usage:
  wget -qO- https://op.oooe.top/install.sh | sh -s -- --repo-only
  wget -qO- https://op.oooe.top/install.sh | sh -s -- --upgrade
  wget -qO- https://op.oooe.top/install.sh | sh -s -- -p <preset>
  wget -qO- https://op.oooe.top/install.sh | sh -s -- -c <config-file|url>
  wget -qO- https://op.oooe.top/install.sh | sh -s -- [--kmod 1|0] [--extra "..."] [CPKG_*=1 ...]
Presets: mu300 (https://op.oooe.top/profiles/<name>.conf)
Options: --dry-run, --base-url URL, --resolve PATH
EOF
}

fetch() {
	url="$1"
	dst="$2"
	if command -v wget >/dev/null 2>&1; then
		wget -qO "$dst" "$url"
	elif command -v curl >/dev/null 2>&1; then
		curl -fsSL "$url" -o "$dst"
	elif command -v uclient-fetch >/dev/null 2>&1; then
		uclient-fetch -qO "$dst" "$url"
	else
		echo "ERROR: neither wget, curl, nor uclient-fetch found" >&2
		exit 1
	fi
}

run_cmd() {
	if [ "$DRY_RUN" -eq 1 ]; then
		printf '[dry-run] %s\n' "$*"
	else
		"$@"
	fi
}

while [ $# -gt 0 ]; do
	case "$1" in
		--repo-only)        MODE="repo-only"; shift ;;
		--upgrade)          MODE="upgrade"; shift ;;
		-p|--preset)        PRESET="$2"; shift 2 ;;
		-c|--config)        CONFIG_SRC="$2"; shift 2 ;;
		--kmod|--with-kmod) KMOD_OVERRIDE="$2"; shift 2 ;;
		--extra)            EXTRA_OVERRIDE="${EXTRA_OVERRIDE:+$EXTRA_OVERRIDE }$2"; shift 2 ;;
		--dry-run)          DRY_RUN=1; shift ;;
		--base-url)         BASE_URL="$2"; shift 2 ;;
		--resolve)          RESOLVE_LOCAL="$2"; shift 2 ;;
		-h|--help)          usage; exit 0 ;;
		*=*)                MACROS="${MACROS:+$MACROS }$1"; shift ;;
		*)                  echo "ERROR: unknown argument: $1" >&2; usage >&2; exit 1 ;;
	esac
done

# 1. Auto-detect package manager, CPU architecture (PKGARCH), and OpenWrt major version
if command -v apk >/dev/null 2>&1; then
	PM="apk"
elif command -v opkg >/dev/null 2>&1; then
	PM="opkg"
else
	echo "ERROR: neither apk nor opkg found (not an OpenWrt system?)" >&2
	exit 1
fi

detect_arch() {
	a=""
	if [ "$PM" = "apk" ]; then
		a="$(apk --print-arch 2>/dev/null || true)"
	fi
	if [ -z "$a" ] && [ -f /etc/os-release ]; then
		a="$(sed -n "s/^OPENWRT_ARCH=['\"]\?\([^'\"]*\)['\"]\?/\1/p" /etc/os-release | head -n 1)"
	fi
	if [ -z "$a" ] && [ "$PM" = "opkg" ]; then
		a="$(opkg print-architecture 2>/dev/null | awk '$2 != "all" && $2 != "noarch" { a = $2 } END { print a }')"
	fi
	printf '%s' "$a"
}

detect_ver() {
	v=""
	if [ -f /etc/openwrt_release ]; then
		v="$(sed -n "s/^DISTRIB_RELEASE=['\"]\?\([^'\"]*\)['\"]\?/\1/p" /etc/openwrt_release | head -n 1)"
	fi
	if [ -z "$v" ] && [ -f /etc/os-release ]; then
		v="$(sed -n "s/^VERSION_ID=['\"]\?\([^'\"]*\)['\"]\?/\1/p" /etc/os-release | head -n 1)"
	fi
	v="${v#v}"
	v="${v%%.*}"
	case "$v" in
		''|*[!0-9]*)
			if [ "$PM" = "apk" ]; then v="25"; else v="24"; fi
			;;
	esac
	printf '%s' "$v"
}

ARCH="$(detect_arch)"
VER="$(detect_ver)"
[ -n "$ARCH" ] || { echo "ERROR: failed to detect OpenWrt PKGARCH" >&2; exit 1; }

echo "==> Detected: pm=$PM arch=$ARCH openwrt_major=$VER mode=$MODE"

# 2. Configure op.oooe.top signing key & repository (idempotent, persisted across sysupgrade)
persist_path() {
	if [ "$DRY_RUN" -eq 1 ]; then return 0; fi
	grep -qxF "$1" /etc/sysupgrade.conf 2>/dev/null || echo "$1" >> /etc/sysupgrade.conf
}

setup_repo() {
	if [ "$PM" = "apk" ]; then
		key_file="/etc/apk/keys/qfeeds.pem"
		repo_file="/etc/apk/repositories.d/qfeeds.list"
		repo_url="${BASE_URL}/apk/${ARCH}/packages.adb"
		if [ "$DRY_RUN" -eq 1 ]; then
			echo "[dry-run] configure $key_file and $repo_file -> $repo_url"
		else
			mkdir -p /etc/apk/keys /etc/apk/repositories.d
			[ -s "$key_file" ] || fetch "${BASE_URL}/keys/qfeeds.pem" "$key_file"
			printf '%s\n' "$repo_url" > "$repo_file"
			persist_path "$key_file"
			persist_path "$repo_file"
		fi
		# Tolerate official feed failure so pure op.oooe.top installs work offline/behind firewall
		run_cmd apk update || echo "WARN: apk update had unreachable feeds; continuing..."
	else
		key_file="/etc/opkg/keys/${USIGN_KEY_ID}"
		feed_file="/etc/opkg/customfeeds.conf"
		feed_line="src/gz qfeeds ${BASE_URL}/ipk/${ARCH}"
		if [ "$DRY_RUN" -eq 1 ]; then
			echo "[dry-run] configure $key_file and $feed_file -> $feed_line"
		else
			mkdir -p /etc/opkg/keys
			[ -s "$key_file" ] || fetch "${BASE_URL}/keys/${USIGN_KEY_ID}" "$key_file"
			touch "$feed_file"
			if grep -q '^src/gz qfeeds ' "$feed_file" 2>/dev/null; then
				sed -i "s|^src/gz qfeeds .*|$feed_line|" "$feed_file"
			else
				printf '%s\n' "$feed_line" >> "$feed_file"
			fi
			persist_path "$key_file"
			persist_path "$feed_file"
		fi
		run_cmd opkg update || echo "WARN: opkg update had unreachable feeds; continuing..."
	fi
}

setup_repo

if [ "$MODE" = "repo-only" ]; then
	echo "==> Repo configured."
	exit 0
fi

# 3. Temp dir & installed check helper
TMP_DIR="$(mktemp -d /tmp/qfeeds.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

is_installed() {
	if [ "$PM" = "apk" ]; then
		apk info -e "$1" >/dev/null 2>&1
	else
		opkg list-installed "$1" 2>/dev/null | grep -q "^${1} "
	fi
}

# 4a. Upgrade-only mode: read auto-generated packages.txt from op.oooe.top and upgrade ONLY installed ones
if [ "$MODE" = "upgrade" ]; then
	PKG_INDEX="$TMP_DIR/packages.txt"
	fetch "${BASE_URL}/packages.txt" "$PKG_INDEX"
	TO_UPGRADE=""
	while IFS= read -r p || [ -n "$p" ]; do
		[ -n "$p" ] || continue
		if is_installed "$p"; then
			TO_UPGRADE="${TO_UPGRADE:+$TO_UPGRADE }$p"
		fi
	done < "$PKG_INDEX"
	if [ -z "$TO_UPGRADE" ]; then
		echo "==> No qfeeds packages currently installed; nothing to upgrade."
		exit 0
	fi
	echo "==> Upgrading installed qfeeds packages: $TO_UPGRADE"
	if [ "$PM" = "apk" ]; then
		run_cmd apk add -u $TO_UPGRADE
	else
		run_cmd opkg upgrade $TO_UPGRADE
	fi
	echo "==> Upgrade complete."
	exit 0
fi

# 4b. Locate or fetch resolve.sh for install mode
if [ -n "$RESOLVE_LOCAL" ]; then
	RESOLVE_SH="$RESOLVE_LOCAL"
elif [ -f "$(dirname "$0")/../profiles/resolve.sh" ]; then
	RESOLVE_SH="$(dirname "$0")/../profiles/resolve.sh"
else
	RESOLVE_SH="$TMP_DIR/resolve.sh"
	fetch "${BASE_URL}/resolve.sh" "$RESOLVE_SH"
	chmod +x "$RESOLVE_SH"
fi

# 4b. Install mode: resolve deterministic package list from preset / config / macros
if [ -n "$PRESET" ] && [ -n "$CONFIG_SRC" ]; then
	echo "ERROR: specify either -p <preset> or -c <config>, not both" >&2
	exit 1
fi

CFG_FILE=""
if [ -n "$PRESET" ]; then
	CFG_FILE="$TMP_DIR/${PRESET}.conf"
	echo "==> Fetching preset: ${BASE_URL}/profiles/${PRESET}.conf"
	fetch "${BASE_URL}/profiles/${PRESET}.conf" "$CFG_FILE"
elif [ -n "$CONFIG_SRC" ]; then
	case "$CONFIG_SRC" in
		http://*|https://*)
			CFG_FILE="$TMP_DIR/config.conf"
			fetch "$CONFIG_SRC" "$CFG_FILE"
			;;
		*)
			CFG_FILE="$CONFIG_SRC"
			;;
	esac
elif [ -z "$MACROS" ] && [ -z "$EXTRA_OVERRIDE" ]; then
	echo "ERROR: specify -p <preset>, -c <config>, CPKG_*=1, --upgrade, or --repo-only" >&2
	usage >&2
	exit 1
fi

set -- --ver "$VER" --format list
if [ -n "$CFG_FILE" ]; then set -- "$@" -c "$CFG_FILE"; fi
if [ -n "$KMOD_OVERRIDE" ]; then set -- "$@" --kmod "$KMOD_OVERRIDE"; fi
if [ -n "$EXTRA_OVERRIDE" ]; then set -- "$@" --extra "$EXTRA_OVERRIDE"; fi
for m in $MACROS; do
	set -- "$@" "$m"
done

PKG_LIST="$(sh "$RESOLVE_SH" "$@")"

DELS=""
ADDS=""
for p in $PKG_LIST; do
	case "$p" in
		-*) DELS="${DELS:+$DELS }${p#-}" ;;
		*)  ADDS="${ADDS:+$ADDS }$p" ;;
	esac
done

# Safely swap dnsmasq -> dnsmasq-full if requested and dnsmasq is installed
for d in $DELS; do
	if is_installed "$d"; then
		if [ "$d" = "dnsmasq" ] && [ -f /etc/config/dhcp ] && [ ! -f /root/dhcp.pre-qfeeds ]; then
			run_cmd cp /etc/config/dhcp /root/dhcp.pre-qfeeds
		fi
		echo "==> Removing conflicting package: $d"
		if [ "$PM" = "apk" ]; then
			run_cmd apk del "$d"
		else
			run_cmd opkg remove "$d"
		fi
	fi
done

if [ -n "$ADDS" ]; then
	echo "==> Installing/upgrading: $ADDS"
	if [ "$PM" = "apk" ]; then
		run_cmd apk add -u $ADDS
	else
		run_cmd opkg install $ADDS
	fi
fi

case " $ADDS " in
	*" shadowsocksx-libev "*)
		if [ -x /etc/init.d/shadowsocks ]; then
			run_cmd /etc/init.d/shadowsocks enable
		fi
		;;
esac

echo "==> Done."
