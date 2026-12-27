#!/bin/sh
# Resolve environment axes (PACKAGE_VERSION, OFFICIAL_FEED) + CPKG_* macros + EXTRA_PKGS
# into a deterministic OpenWrt package list. Pure POSIX /bin/sh (CI & BusyBox ash).
# All CPKG_* macros default to 0 (explicit opt-in, zero hidden defaults).
#
# OFFICIAL_FEED levels (progressive):
#   0 = no official feed (only qfeeds DIY packages + EXTRA_PKGS)
#   1 = official user-space feed only, no kmod (e.g. MU300 / custom kernel)
#   2 = full official feed including kmod (default; ImageBuilder / source / official)
#
# Usage:
#   resolve.sh [--ver N] [--feed 0|1|2] [--format ib|dotcfg|apk|opkg|list]
#              [--extra "pkg1 -pkg2"] [CPKG_A=1,CPKG_B=1 ...]
set -eu

PACKAGE_VERSION="${PACKAGE_VERSION:-25}"
OFFICIAL_FEED="${OFFICIAL_FEED:-2}"
FORMAT="ib"
EXTRA_PKGS="${EXTRA_PKGS:-}"

apply_kv_list() {
	old_ifs="$IFS"; IFS=','; set -- $1; IFS="$old_ifs"
	for item in "$@"; do
		[ -n "$item" ] || continue
		k="${item%%=*}"; v="${item#*=}"
		case "$k" in
			CPKG_*|PACKAGE_VERSION|OFFICIAL_FEED)
				case "$k" in *[!A-Z0-9_]*) echo "ERROR: invalid key: '$k'" >&2; exit 1 ;; esac
				case "$v" in ''|*[!0-9]*) echo "ERROR: non-numeric value for $k: '$v'" >&2; exit 1 ;; esac
				eval "$k=\$v"
				;;
			*) echo "ERROR: invalid macro: '$item'" >&2; exit 1 ;;
		esac
	done
}

while [ $# -gt 0 ]; do
	case "$1" in
		--ver)    PACKAGE_VERSION="$2"; shift 2 ;;
		--feed)   OFFICIAL_FEED="$2"; shift 2 ;;
		--format) FORMAT="$2"; shift 2 ;;
		--extra)  EXTRA_PKGS="${EXTRA_PKGS:+$EXTRA_PKGS }$2"; shift 2 ;;
		*=*)      apply_kv_list "$1"; shift ;;
		*)        echo "ERROR: unknown argument: $1" >&2; exit 1 ;;
	esac
done

PKGS=""
# add: official feed packages (skipped when OFFICIAL_FEED=0)
add()  { [ "$OFFICIAL_FEED" -eq 0 ] && return 0; for p in "$@"; do PKGS="$PKGS $p"; done; }
# addq: qfeeds DIY packages (always available even when OFFICIAL_FEED=0)
addq() { for p in "$@"; do PKGS="$PKGS $p"; done; }

# 0. OpenWrt < 21 does not ship SSL by default; needed for HTTPS feeds
[ "$PACKAGE_VERSION" -lt 21 ] && add libustream-mbedtls ca-bundle

# 1. LuCI + Chinese (allowed under OFFICIAL_FEED>=1 since OpenWrt images ship with firewall)
if [ "${CPKG_LUCI:-0}" -ne 0 ]; then
	add luci luci-i18n-base-zh-cn luci-i18n-firewall-zh-cn
	[ "$PACKAGE_VERSION" -ge 19 ] && [ "$PACKAGE_VERSION" -le 23 ] && add luci-i18n-opkg-zh-cn
	[ "$PACKAGE_VERSION" -ge 24 ] && add luci-i18n-package-manager-zh-cn
fi

# 2. DIY base keep/daemon helpers (pure shell, kernel-independent)
[ "${CPKG_DIY_BASE:-0}" -ne 0 ] && addq basekeep easydeamon

# 3. Transparent proxy SS suite (requires kernel TPROXY capability: OFFICIAL_FEED=2)
#    =1: core SS + rules + TPROXY kmod + dnsmultizone (no dnsmasq-full domain-set routing)
#    =2: full (adds -dnsmasq + dnsmasq-full for domain-based nftset/ipset routing)
if [ "${CPKG_SS:-0}" -ge 1 ] && [ "$OFFICIAL_FEED" -ge 2 ]; then
	[ "${CPKG_SS:-0}" -ge 2 ] && add -dnsmasq dnsmasq-full
	addq luci-app-shadowsocksx shadowsocksx-libev hev-socks5x-tproxy
	if [ "$PACKAGE_VERSION" -ge 19 ]; then addq luci-i18n-shadowsocksx-zh-cn
	else addq luci-i18n-shadowsocksx-zh_Hans; fi
	if [ "$PACKAGE_VERSION" -ge 23 ]; then
		addq shadowsocksx-rules-nftables
		add kmod-nft-tproxy kmod-nft-nat
	else
		addq shadowsocksx-rules-iptables
		add ipset iptables-mod-tproxy kmod-ipt-nat kmod-ipt-nat6 \
			iptables-mod-extra iptables-mod-conntrack-extra
		[ "$PACKAGE_VERSION" -ge 22 ] && add ip6tables-zz-legacy
	fi
	addq dnsmultizone
fi

# Net drivers
if [ "${CPKG_NET_DRIVER:-0}" -ne 0 ]; then
	add kmod-igb
	[ "$PACKAGE_VERSION" -ge 21 ] && add kmod-igc
fi

# Extra wireless drivers & firmware
if [ "${CPKG_WIRELESS_EXTRA:-0}" -ne 0 ]; then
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
if [ "${CPKG_DISK:-0}" -ne 0 ]; then
	add fdisk e2fsprogs smartmontools fstrim hdparm blkid block-mount \
		kmod-fs-vfat kmod-fs-exfat kmod-fs-ext4 ntfs-3g
	[ "$PACKAGE_VERSION" -ge 21 ] && add parted
	add luci-app-hd-idle luci-i18n-hd-idle-zh-cn
	addq findfile mlocate
fi

# USB storage & USB cellular/tethering NICs
if [ "${CPKG_USB:-0}" -ne 0 ]; then
	add kmod-usb-storage kmod-usb-storage-extras kmod-usb-storage-uas \
		kmod-usb-net kmod-usb-net-rndis kmod-usb-net-cdc-ether kmod-usb-net-cdc-ncm
fi

# Samba
if [ "${CPKG_SMB:-0}" -ne 0 ]; then
	add shadow-useradd
	if [ "$PACKAGE_VERSION" -ge 21 ]; then add samba4-server; else add samba36-server; fi
fi

# Podman
[ "${CPKG_PODMAN:-0}" -ne 0 ] && add podman

# L2TP / IPsec
if [ "${CPKG_L2TP:-0}" -ne 0 ]; then
	add xl2tpd strongswan-minimal strongswan-mod-des kmod-crypto-rng kmod-crypto-sha256
fi

# QUIC tunnel
[ "${CPKG_TCPTUN:-0}" -ne 0 ] && addq quictun

# QEMU / KVM (TCG software emulation works at OFFICIAL_FEED=1; tun/kvm require OFFICIAL_FEED=2)
if [ "${CPKG_QEMU:-0}" -ge 1 ]; then
	add qemu-x86_64-softmmu qemu-bridge-helper kmod-tun
	[ "$PACKAGE_VERSION" -ge 19 ] && add qemu-img
fi
[ "${CPKG_QEMU:-0}" -ge 2 ] && add kmod-kvm-intel kmod-kvm-amd

# Network services: wireguard, wol, ddns, socat, natmap, intraportmap
if [ "${CPKG_NET_SERVICE:-0}" -ne 0 ]; then
	add luci-proto-wireguard qrencode luci-app-wol luci-i18n-wol-zh-cn \
		luci-app-ddns ca-certificates luci-i18n-ddns-zh-cn socat
	[ "$PACKAGE_VERSION" -ge 21 ] && add ddns-scripts-cloudflare
	[ "$PACKAGE_VERSION" -ge 22 ] && add ddns-scripts-dnspod natmap luci-app-natmap
	[ "$PACKAGE_VERSION" -ge 23 ] && add luci-i18n-natmap-zh-cn
	addq intraportmap
fi

# Diagnostics & QoS tools
if [ "${CPKG_TOOLS:-0}" -ne 0 ]; then
	add lm-sensors tcpdump ss tc kmod-netem kmod-ifb
	if [ "$PACKAGE_VERSION" -ge 22 ]; then add kmod-sched-prio; else add kmod-sched; fi
fi

# Filter kmod-dependent packages (verified against OpenWrt 24.10 & 25.12) when OFFICIAL_FEED<2
FILTERED=""
SEEN=" "
for p in $PKGS; do
	if [ "$OFFICIAL_FEED" -lt 2 ]; then
		case "$p" in
			kmod-*|-kmod-*|ss|tc|luci-proto-wireguard|qrencode|ath10k-firmware-qca6174|\
			ipset|iptables-mod-*|ntfs-3g|podman|xl2tpd|strongswan-*) continue ;;
		esac
	fi
	case "$SEEN" in *" $p "*) continue ;; esac
	SEEN="${SEEN}${p} "
	FILTERED="${FILTERED:+$FILTERED }$p"
done

# Apply final EXTRA_PKGS supplement / override (exempt from OFFICIAL_FEED filtering)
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
