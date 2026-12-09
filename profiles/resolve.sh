#!/usr/bin/env bash
# Resolve CPKG_* feature macros + OpenWrt major version into a package list.
#
# Usage:
#   resolve.sh [--ver N] [--format ib|dotcfg|apk|opkg] [--with-kmod 0|1] [CPKG_A=1,CPKG_B=1 ...]
#
# Examples:
#   resolve.sh --ver 25 --format ib "CPKG_TCPTUN=1,CPKG_NET_SERVICE=1,CPKG_TOOLS=1"
#   resolve.sh --ver 25 --format dotcfg "CPKG_TCPTUN=1,CPKG_NET_SERVICE=1" >> .config
#   resolve.sh --ver 25 --format apk --with-kmod 0 "CPKG_TCPTUN=1,CPKG_NET_SERVICE=1"
set -euo pipefail

PACKAGE_VERSION="${PACKAGE_VERSION:-25}"
FORMAT="ib"
WITH_KMOD=1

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

usage() {
	sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
}

apply_kv() {
	local item k v
	IFS=',' read -ra items <<< "$1"
	for item in "${items[@]}"; do
		[ -n "$item" ] || continue
		if [[ "$item" =~ ^(CPKG_[A-Z0-9_]+|PACKAGE_VERSION)=([0-9]+)$ ]]; then
			k="${BASH_REMATCH[1]}"
			v="${BASH_REMATCH[2]}"
			printf -v "$k" '%s' "$v"
		else
			echo "ERROR: invalid macro assignment: '$item'" >&2
			exit 1
		fi
	done
}

while [ $# -gt 0 ]; do
	case "$1" in
		--ver)       PACKAGE_VERSION="$2"; shift 2 ;;
		--format)    FORMAT="$2"; shift 2 ;;
		--with-kmod) WITH_KMOD="$2"; shift 2 ;;
		-h|--help)   usage; exit 0 ;;
		*=*)         apply_kv "$1"; shift ;;
		*)           echo "ERROR: unknown argument: $1" >&2; exit 1 ;;
	esac
done

case "$FORMAT" in
	ib|dotcfg|apk|opkg) ;;
	*) echo "ERROR: unsupported --format '$FORMAT' (expected ib|dotcfg|apk|opkg)" >&2; exit 1 ;;
esac

PKGS=()
add() {
	local p
	for p in "$@"; do
		PKGS+=("$p")
	done
}

# LuCI base + dnsmasq-full
add -dnsmasq dnsmasq-full luci luci-i18n-base-zh-cn luci-i18n-firewall-zh-cn
if [ "$PACKAGE_VERSION" -ge 19 ] && [ "$PACKAGE_VERSION" -le 23 ]; then
	add luci-i18n-opkg-zh-cn
fi
if [ "$PACKAGE_VERSION" -ge 24 ]; then
	add luci-i18n-package-manager-zh-cn
fi

# Net drivers
if [ "$CPKG_NET_DRIVER" -ne 0 ]; then
	add kmod-igb
	[ "$PACKAGE_VERSION" -ge 21 ] && add kmod-igc
fi

# Extra wireless drivers & firmware
if [ "$CPKG_WIRELESS_EXTRA" -ne 0 ]; then
	if [ "$PACKAGE_VERSION" -ge 23 ]; then
		add wpad-basic-mbedtls
	elif [ "$PACKAGE_VERSION" -ge 21 ]; then
		add wpad-basic-wolfssl
	elif [ "$PACKAGE_VERSION" -ge 19 ]; then
		add wpad-basic
	else
		add wpad-mini iwinfo
	fi

	[ "$PACKAGE_VERSION" -ge 18 ] && add kmod-ath10k ath10k-firmware-qca6174
	[ "$PACKAGE_VERSION" -ge 18 ] && add kmod-mt76x2 kmod-mt76x2u
	[ "$PACKAGE_VERSION" -ge 21 ] && add kmod-mt7921e
	[ "$PACKAGE_VERSION" -ge 22 ] && add kmod-mt7921u kmod-mt7921-firmware
	[ "$PACKAGE_VERSION" -ge 23 ] && add kmod-mt7922-firmware
	[ "$PACKAGE_VERSION" -ge 23 ] && add kmod-mt7925e kmod-mt7925u
	[ "$PACKAGE_VERSION" -ge 24 ] && add kmod-mt7925-firmware
fi

# Disk & filesystems + hd-idle + findfile/mlocate
if [ "$CPKG_DISK" -ne 0 ]; then
	add fdisk e2fsprogs smartmontools fstrim hdparm blkid block-mount \
		kmod-fs-vfat kmod-fs-exfat kmod-fs-ext4 ntfs-3g
	[ "$PACKAGE_VERSION" -ge 21 ] && add parted
	add luci-app-hd-idle luci-i18n-hd-idle-zh-cn
	add findfile mlocate
fi

# USB storage & USB cellular/tethering NICs
if [ "$CPKG_USB" -ne 0 ]; then
	add kmod-usb-storage kmod-usb-storage-extras kmod-usb-storage-uas \
		kmod-usb-net kmod-usb-net-rndis kmod-usb-net-cdc-ether kmod-usb-net-cdc-ncm
fi

# Samba
if [ "$CPKG_SMB" -ne 0 ]; then
	add shadow-useradd
	if [ "$PACKAGE_VERSION" -ge 21 ]; then
		add samba4-server
	else
		add samba36-server
	fi
fi

# Podman
[ "$CPKG_PODMAN" -ne 0 ] && add podman

# L2TP / IPsec
if [ "$CPKG_L2TP" -ne 0 ]; then
	add xl2tpd strongswan-minimal strongswan-mod-des kmod-crypto-rng kmod-crypto-sha256
fi

# QUIC tunnel
[ "$CPKG_TCPTUN" -ne 0 ] && add quictun

# QEMU / KVM
if [ "$CPKG_QEMU" -ge 1 ]; then
	add qemu-x86_64-softmmu qemu-bridge-helper kmod-tun
	[ "$PACKAGE_VERSION" -ge 19 ] && add qemu-img
fi
if [ "$CPKG_QEMU" -ge 2 ]; then
	add kmod-kvm-intel kmod-kvm-amd
fi

# Network services: wireguard, wol, ddns, mentohust-rp, socat, natmap, intraportmap
if [ "$CPKG_NET_SERVICE" -ne 0 ]; then
	add luci-proto-wireguard qrencode
	add luci-app-wol luci-i18n-wol-zh-cn
	add luci-app-ddns ca-certificates luci-i18n-ddns-zh-cn
	[ "$PACKAGE_VERSION" -ge 21 ] && add ddns-scripts-cloudflare
	[ "$PACKAGE_VERSION" -ge 22 ] && add ddns-scripts-dnspod
	add mentohust-rp socat
	if [ "$PACKAGE_VERSION" -ge 22 ]; then
		add natmap luci-app-natmap
		[ "$PACKAGE_VERSION" -ge 23 ] && add luci-i18n-natmap-zh-cn
	fi
	add intraportmap
fi

# Diagnostics & QoS tools
if [ "$CPKG_TOOLS" -ne 0 ]; then
	add lm-sensors tcpdump ss tc kmod-netem kmod-ifb
	if [ "$PACKAGE_VERSION" -ge 22 ]; then
		add kmod-sched-prio
	else
		add kmod-sched
	fi
fi

# Core qfeeds suite: shadowsocksx, rules, basekeep, easydeamon, dnsmultizone
add luci-app-shadowsocksx shadowsocksx-libev
if [ "$PACKAGE_VERSION" -ge 19 ]; then
	add luci-i18n-shadowsocksx-zh-cn
else
	add luci-i18n-shadowsocksx-zh_Hans
fi
if [ "$PACKAGE_VERSION" -ge 23 ]; then
	add shadowsocksx-rules-nftables kmod-nft-tproxy kmod-nft-nat
else
	add shadowsocksx-rules-iptables ipset iptables-mod-tproxy kmod-ipt-nat kmod-ipt-nat6 \
		iptables-mod-extra iptables-mod-conntrack-extra
	[ "$PACKAGE_VERSION" -ge 22 ] && add ip6tables-zz-legacy
fi
add basekeep easydeamon dnsmultizone

# Filter kmods (and ss, which pulls kmod-netlink-diag) when WITH_KMOD=0, and deduplicate
FILTERED=()
declare -A SEEN=()
for p in "${PKGS[@]}"; do
	if [ "$WITH_KMOD" -eq 0 ]; then
		case "$p" in
			kmod-*|-kmod-*|ss) continue ;;
		esac
	fi
	[ -n "${SEEN[$p]:-}" ] && continue
	SEEN["$p"]=1
	FILTERED+=("$p")
done

case "$FORMAT" in
	ib)
		printf '%s\n' "${FILTERED[*]}"
		;;
	dotcfg)
		for p in "${FILTERED[@]}"; do
			if [[ "$p" == -* ]]; then
				printf '# CONFIG_PACKAGE_%s is not set\n' "${p#-}"
			else
				printf 'CONFIG_PACKAGE_%s=y\n' "$p"
			fi
		done
		;;
	apk|opkg)
		DELS=()
		ADDS=()
		for p in "${FILTERED[@]}"; do
			if [[ "$p" == -* ]]; then
				DELS+=("${p#-}")
			else
				ADDS+=("$p")
			fi
		done
		if [ "$FORMAT" = "apk" ]; then
			[ ${#DELS[@]} -gt 0 ] && printf 'apk del %s\n' "${DELS[*]}"
			[ ${#ADDS[@]} -gt 0 ] && printf 'apk add %s\n' "${ADDS[*]}"
		else
			[ ${#DELS[@]} -gt 0 ] && printf 'opkg remove %s\n' "${DELS[*]}"
			[ ${#ADDS[@]} -gt 0 ] && printf 'opkg install %s\n' "${ADDS[*]}"
		fi
		;;
esac
