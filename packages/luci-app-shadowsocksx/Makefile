#
# Copyright (C) 2016-2026 Jian Chang <aa65535@live.com>
#
# This is free software, licensed under the GNU General Public License v3.
# See /LICENSE for more information.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-shadowsocksx
PKG_VERSION:=3.0.0
PKG_RELEASE:=10

PKG_LICENSE:=GPLv3
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=Jian Chang <aa65535@live.com>

LUCI_TITLE:=LuCI Support for shadowsocksx-libev
LUCI_DESCRIPTION:=\
	Multi-zone transparent proxy for shadowsocksx-libev: per-zone TCP / \
	UDP / DNS exits, ordered IP rules and dnsmasq-filled sets, optional \
	dnsmultizone DNS split. Firewall rules come from shadowsocksx-rules.
LUCI_DEPENDS:=
LUCI_PKGARCH:=all

PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)

# /etc/shadowsocks/ holds user IP lists and configs, kept across sysupgrade
define Package/luci-app-shadowsocksx/conffiles
/etc/config/shadowsocks
/etc/shadowsocks/
endef

define Package/luci-app-shadowsocksx/postinst
#!/bin/sh
if [ -z "$${IPKG_INSTROOT}" ]; then
	if [ -f /etc/uci-defaults/luci-shadowsocks ]; then
		( . /etc/uci-defaults/luci-shadowsocks ) && \
		rm -f /etc/uci-defaults/luci-shadowsocks
	fi
	chmod 755 /usr/libexec/rpcd/luci.shadowsocksx 2>/dev/null
	rm -rf /tmp/luci-indexcache /tmp/luci-modulecache
	[ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd reload >/dev/null 2>&1
fi
exit 0
endef

# Package definitions must precede luci.mk, which builds the package
include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature
