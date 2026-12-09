#!/bin/sh
# Resolve environment axes (PACKAGE_VERSION, HAS_KMOD) + CPKG_* macros + EXTRA_PKGS
# into a deterministic OpenWrt package list. Pure POSIX /bin/sh (CI & BusyBox ash).
#
# Usage:
#   resolve.sh [--ver N] [--kmod 1|0] [--format ib|dotcfg|apk|opkg|list]
#              [--list-qfeeds] [--extra "pkg1 -pkg2"]
#              [-c <config-file>] [CPKG_A=1,CPKG_B=1 ...]
set -eu

# Environment axes (peer level)
PACKAGE_VERSION="${PACKAGE_VERSION:-25}"
HAS_KMOD="${HAS_KMOD:-1}"
FORMAT="ib"
LIST_QFEEDS=0

# Extracted base macros (default 1 for backward compatibility with existing configs)
CPKG_LUCI="${CPKG_LUCI:-1}"
CPKG_DIY_BASE="${CPKG_DIY_BASE:-1}"
CPKG_SS="${CPKG_SS:-1}"

# Feature macros (original 11)
CPKG_NET_DRIVER="${CPKG_NET_DRIVER:-0}"
CPKG_WIRELESS_EXTRA="${CPKG_WIRELESS_EXTRA:-0}"
CPKG_DISK="${CPKG_DISK:-0}"
CPKG_USB="${CPKG_USB:-0}"
CPKG_SMB="${CPKG_SMB:-0}"
CPKG_QEMU="${CPKG_QEMU:-0}"
CPKG_PODMAN="${CPKG_PODMAN:-0}"
CPKG_L2TP="${CPKG_L2TP:-0}"
CPKG_TCPTUN="${CPKG_TCPTUN:-0}"
CPKG_NET_SERVICE="${CPKG_NET_SERVICE:-0}"
CPKG_TOOLS="${CPKG_TOOLS:-0}"

# Final manual supplement / override (exempt from HAS_KMOD filtering)
EXTRA_PKGS="${EXTRA_PKGS:-}"

apply_kv() {
	k="${1%%=*}"; v="${1#*=}"
	case "$v" in \"*\") v="${v#\"}"; v="${v%\"}" ;; \'*\') v="${v#\'}"; v="${v%\'}" ;; esac
	case "$k" in
		CPKG_LUCI|CPKG_DIY_BASE|CPKG_SS|\
		CPKG_NET_DRIVER|CPKG_WIRELESS_EXTRA|CPKG_DISK|CPKG_USB|CPKG_SMB|\
		CPKG_QEMU|CPKG_PODMAN|CPKG_L2TP|CPKG_TCPTUN|CPKG_NET_SERVICE|CPKG_TOOLS|\
		PACKAGE_VERSION|HAS_KMOD)
			case "$v" in ''|*[!0-9]*) echo "ERROR: non-numeric value for $k: '$v'" >&2; exit 1 ;; esac
			eval "$k=\$v"
			;;
		EXTRA_PKGS)
			EXTRA_PKGS="${EXTRA_PKGS:+$EXTRA_PKGS }$v"
			;;
		*)
			if [ "${2:-strict}" = "strict" ]; then
				echo "ERROR: invalid macro: '$1'" >&2
				exit 1
			fi
			;;
	esac
}

apply_kv_list() {
	old_ifs="$IFS"; IFS=','; set -- $1; IFS="$old_ifs"
	for item in "$@"; do
		[ -n "$item" ] || continue
		apply_kv "$item" strict
	done
}

load_cfg() {
	[ -f "$1" ] || { echo "ERROR: config not found: '$1'" >&2; exit 1; }
	while IFS= read -r line || [ -n "$line" ]; do
		line="${line%%#*}"
		line="$(printf '%s' "$line" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
		case "$line" in *=*) apply_kv "$line" lenient ;; esac
	done < "$1"
}

while [ $# -gt 0 ]; do
	case "$1" in
		--ver)              PACKAGE_VERSION="$2"; shift 2 ;;
		--kmod|--with-kmod) HAS_KMOD="$2"; shift 2 ;;
		--format)           FORMAT="$2"; shift 2 ;;
		--extra)            EXTRA_PKGS="${EXTRA_PKGS:+$EXTRA_PKGS }$2"; shift 2 ;;
		--list-qfeeds)      LIST_QFEEDS=1; shift ;;
		-c|--config)        load_cfg "$2"; shift 2 ;;
		*=*)                apply_kv_list "$1"; shift ;;
		*)                  echo "ERROR: unknown argument: $1" >&2; exit 1 ;;
	esac
done

# Emit version-matched op.oooe.top custom package names (for install.sh --upgrade)
if [ "$LIST_QFEEDS" -eq 1 ]; then
	if [ "$PACKAGE_VERSION" -ge 19 ]; then ss_i18n="luci-i18n-shadowsocksx-zh-cn"
	else ss_i18n="luci-i18n-shadowsocksx-zh_Hans"; fi
	if [ "$PACKAGE_VERSION" -ge 23 ]; then ss_rules="shadowsocksx-rules-nftables"
	else ss_rules="shadowsocksx-rules-iptables"; fi
	for p in basekeep dnsmultizone easydeamon findfile intraportmap \
		luci-app-shadowsocksx "$ss_i18n" mlocate quictun \
		shadowsocksx-libev "$ss_rules"; do
		printf '%s\n' "$p"
	done
	exit 0
fi

PKGS=""
add() { for p in "$@"; do PKGS="$PKGS $p"; done; }

# 1. LuCI + Chinese (allowed under HAS_KMOD=0 since OpenWrt images ship with firewall)
if [ "$CPKG_LUCI" -ne 0 ]; then
	add luci luci-i18n-base-zh-cn luci-i18n-firewall-zh-cn
	[ "$PACKAGE_VERSION" -ge 19 ] && [ "$PACKAGE_VERSION" -le 23 ] && add luci-i18n-opkg-zh-cn
	[ "$PACKAGE_VERSION" -ge 24 ] && add luci-i18n-package-manager-zh-cn
fi

# 2. DIY base keep/daemon helpers (pure shell, kernel-independent)
[ "$CPKG_DIY_BASE" -ne 0 ] && add basekeep easydeamon

# 3. Transparent proxy SS suite (requires kernel TPROXY capability)
if [ "$CPKG_SS" -ne 0 ] && [ "$HAS_KMOD" -ne 0 ]; then
	add -dnsmasq dnsmasq-full luci-app-shadowsocksx shadowsocksx-libev
	if [ "$PACKAGE_VERSION" -ge 19 ]; then add luci-i18n-shadowsocksx-zh-cn
	else add luci-i18n-shadowsocksx-zh_Hans; fi
	if [ "$PACKAGE_VERSION" -ge 23 ]; then
		add shadowsocksx-rules-nftables kmod-nft-tproxy kmod-nft-nat
	else
		add shadowsocksx-rules-iptables ipset iptables-mod-tproxy kmod-ipt-nat kmod-ipt-nat6 \
			iptables-mod-extra iptables-mod-conntrack-extra
		[ "$PACKAGE_VERSION" -ge 22 ] && add ip6tables-zz-legacy
	fi
	add dnsmultizone
fi

# Net drivers
if [ "$CPKG_NET_DRIVER" -ne 0 ]; then
	add kmod-igb
	[ "$PACKAGE_VERSION" -ge 21 ] && add kmod-igc
fi

# Extra wireless drivers & firmware
if [ "$CPKG_WIRELESS_EXTRA" -ne 0 ]; then
	if [ "$PACKAGE_VERSION" -ge 23 ]; then   add wpad-basic-mbedtls
	elif [ "$PACKAGE_VERSION" -ge 21 ]; then add wpad-basic-wolfssl
	elif [ "$PACKAGE_VERSION" -ge 19 ]; then add wpad-basic
	else add wpad-mini iwinfo; fi
	[ "$PACKAGE_VERSION" -ge 18 ] && add kmod-ath10k ath10k-firmware-qca6174 kmod-mt76x2 kmod-mt76x2u
	[ "$PACKAGE_VERSION" -ge 21 ] && add kmod-mt7921e
	[ "$PACKAGE_VERSION" -ge 22 ] && add kmod-mt7921u kmod-mt7921-firmware
	[ "$PACKAGE_VERSION" -ge 23 ] && add kmod-mt7922-firmware kmod-mt7925e kmod-mt7925u
	[ "$PACKAGE_VERSION" -ge 24 ] && add kmod-mt7925-firmware
fi

# Disk & filesystems + hd-idle + findfile/mlocate
if [ "$CPKG_DISK" -ne 0 ]; then
	add fdisk e2fsprogs smartmontools fstrim hdparm blkid block-mount \
		kmod-fs-vfat kmod-fs-exfat kmod-fs-ext4 ntfs-3g
	[ "$PACKAGE_VERSION" -ge 21 ] && add parted
	add luci-app-hd-idle luci-i18n-hd-idle-zh-cn findfile mlocate
fi

# USB storage & USB cellular/tethering NICs
if [ "$CPKG_USB" -ne 0 ]; then
	add kmod-usb-storage kmod-usb-storage-extras kmod-usb-storage-uas \
		kmod-usb-net kmod-usb-net-rndis kmod-usb-net-cdc-ether kmod-usb-net-cdc-ncm
fi

# Samba
if [ "$CPKG_SMB" -ne 0 ]; then
	add shadow-useradd
	if [ "$PACKAGE_VERSION" -ge 21 ]; then add samba4-server; else add samba36-server; fi
fi

# Podman
[ "$CPKG_PODMAN" -ne 0 ] && add podman

# L2TP / IPsec
if [ "$CPKG_L2TP" -ne 0 ]; then
	add xl2tpd strongswan-minimal strongswan-mod-des kmod-crypto-rng kmod-crypto-sha256
fi

# QUIC tunnel
[ "$CPKG_TCPTUN" -ne 0 ] && add quictun

# QEMU / KVM (TCG software emulation works without kmod; tun/kvm skipped when HAS_KMOD=0)
if [ "$CPKG_QEMU" -ge 1 ]; then
	add qemu-x86_64-softmmu qemu-bridge-helper kmod-tun
	[ "$PACKAGE_VERSION" -ge 19 ] && add qemu-img
fi
[ "$CPKG_QEMU" -ge 2 ] && add kmod-kvm-intel kmod-kvm-amd

# Network services: wireguard, wol, ddns, socat, natmap, intraportmap
if [ "$CPKG_NET_SERVICE" -ne 0 ]; then
	add luci-proto-wireguard qrencode luci-app-wol luci-i18n-wol-zh-cn \
		luci-app-ddns ca-certificates luci-i18n-ddns-zh-cn socat
	[ "$PACKAGE_VERSION" -ge 21 ] && add ddns-scripts-cloudflare
	[ "$PACKAGE_VERSION" -ge 22 ] && add ddns-scripts-dnspod natmap luci-app-natmap
	[ "$PACKAGE_VERSION" -ge 23 ] && add luci-i18n-natmap-zh-cn
	add intraportmap
fi

# Diagnostics & QoS tools
if [ "$CPKG_TOOLS" -ne 0 ]; then
	add lm-sensors tcpdump ss tc kmod-netem kmod-ifb
	if [ "$PACKAGE_VERSION" -ge 22 ]; then add kmod-sched-prio; else add kmod-sched; fi
fi

# Filter kmod-dependent packages (verified against OpenWrt 24.10 & 25.12) when HAS_KMOD=0
FILTERED=""
SEEN=" "
for p in $PKGS; do
	if [ "$HAS_KMOD" -eq 0 ]; then
		case "$p" in
			kmod-*|-kmod-*|ss|tc|luci-proto-wireguard|qrencode|ath10k-firmware-qca6174|\
			ipset|iptables-mod-*|ntfs-3g|podman|xl2tpd|strongswan-*) continue ;;
		esac
	fi
	case "$SEEN" in *" $p "*) continue ;; esac
	SEEN="${SEEN}${p} "
	FILTERED="${FILTERED:+$FILTERED }$p"
done

# Apply final EXTRA_PKGS supplement / override (exempt from HAS_KMOD filtering)
for p in $EXTRA_PKGS; do
	case "$p" in
		-*)
			target="${p#-}"
			case " $FILTERED " in
				*" $target "*)
					NEW=""
					for x in $FILTERED; do [ "$x" = "$target" ] || NEW="${NEW:+$NEW }$x"; done
					FILTERED="$NEW"
					;;
				*)
					case " $FILTERED " in *" $p "*) ;; *) FILTERED="${FILTERED:+$FILTERED }$p" ;; esac
					;;
			esac
			;;
		*)
			case " $FILTERED " in *" $p "*) ;; *) FILTERED="${FILTERED:+$FILTERED }$p" ;; esac
			;;
	esac
done

case "$FORMAT" in
	ib)     printf '%s\n' "$FILTERED" ;;
	list)   for p in $FILTERED; do printf '%s\n' "$p"; done ;;
	dotcfg) for p in $FILTERED; do
				case "$p" in
					-*) printf '# CONFIG_PACKAGE_%s is not set\n' "${p#-}" ;;
					*)  printf 'CONFIG_PACKAGE_%s=y\n' "$p" ;;
				esac
			done ;;
	apk|opkg)
		DELS=""; ADDS=""
		for p in $FILTERED; do
			case "$p" in
				-*) DELS="${DELS:+$DELS }${p#-}" ;;
				*)  ADDS="${ADDS:+$ADDS }$p" ;;
			esac
		done
		if [ "$FORMAT" = "apk" ]; then
			if [ -n "$DELS" ]; then printf 'apk del %s\n' "$DELS"; fi
			if [ -n "$ADDS" ]; then printf 'apk add %s\n' "$ADDS"; fi
		else
			if [ -n "$DELS" ]; then printf 'opkg remove %s\n' "$DELS"; fi
			if [ -n "$ADDS" ]; then printf 'opkg install %s\n' "$ADDS"; fi
		fi ;;
	*) echo "ERROR: unsupported --format '$FORMAT'" >&2; exit 1 ;;
esac
