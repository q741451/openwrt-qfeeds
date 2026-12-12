#
# This is free software, licensed under the GNU General Public License v3.
# See /LICENSE for more information.
#
# Backend-swappable /usr/bin/ss-rules for luci-app-shadowsocksx.
#
# luci-app-shadowsocksx's init.d script, rpcd backend, and LuCI JS
# frontend never call iptables/nftables directly - they only ever
# shell out to `/usr/bin/ss-rules <same CLI flags>`. That means the
# firewall backend can be swapped out entirely below that CLI contract
# without touching anything else in luci-app-shadowsocksx.
#
# Two variant packages ship here, each providing the virtual
# "shadowsocksx-rules" package that luci-app-shadowsocksx depends on:
#
#   shadowsocksx-rules-iptables  - the original iptables+ipset ss-rules
#                                  (works everywhere, incl. targets
#                                  that predate firewall4, and 22.03
#                                  targets where dnsmasq doesn't have
#                                  nftset support yet)
#   shadowsocksx-rules-nftables  - nftables+nftset native rewrite (for
#                                  targets where both firewall4 AND a
#                                  dnsmasq new enough for nftset are
#                                  available - see FIREWALL_BACKEND in
#                                  build.sh for the exact version cut)
#
# Which one actually lands in a given image is decided once, in
# imgbuild.sh, based on FIREWALL_BACKEND - not here. This Makefile just
# needs both to be buildable; only the one imgbuild.sh names in its
# PACKAGES= list actually gets installed into a given profile's image.

include $(TOPDIR)/rules.mk

PKG_NAME:=shadowsocksx-rules
PKG_VERSION:=1.0
PKG_RELEASE:=3

PKG_LICENSE:=GPLv3

include $(INCLUDE_DIR)/package.mk

# dependencies are installed by imagebuilder/22/imgbuild.sh
define Package/shadowsocksx-rules/Default
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Firewall rules backend for luci-app-shadowsocksx
  URL:=https://github.com/aa65535/openwrt-shadowsocks
  PKGARCH:=all
endef

define Package/shadowsocksx-rules-iptables
$(call Package/shadowsocksx-rules/Default)
  TITLE += (iptables/ipset backend)
  DEPENDS:=
  PROVIDES:=shadowsocksx-rules
endef

define Package/shadowsocksx-rules-nftables
$(call Package/shadowsocksx-rules/Default)
  TITLE += (nftables/nftset backend)
  DEPENDS:=
  PROVIDES:=shadowsocksx-rules
endef

define Package/shadowsocksx-rules/description
  Provides /usr/bin/ss-rules, the transparent-proxy firewall rule
  generator luci-app-shadowsocksx's init script and LuCI frontend call
  into. Install exactly one of the -iptables / -nftables variants.
endef

Package/shadowsocksx-rules-iptables/description = $(Package/shadowsocksx-rules/description)
Package/shadowsocksx-rules-nftables/description = $(Package/shadowsocksx-rules/description)

define Build/Compile
endef

define Package/shadowsocksx-rules/postinst
#!/bin/sh
if [ -z "$${IPKG_INSTROOT}" ]; then
	if [ -f /etc/uci-defaults/luci-shadowsocks-rules ]; then
		( . /etc/uci-defaults/luci-shadowsocks-rules ) && \
		rm -f /etc/uci-defaults/luci-shadowsocks-rules
	fi
	rm -rf /tmp/luci-indexcache /tmp/luci-modulecache
fi
exit 0
endef

Package/shadowsocksx-rules-iptables/postinst = $(Package/shadowsocksx-rules/postinst)
Package/shadowsocksx-rules-nftables/postinst = $(Package/shadowsocksx-rules/postinst)

define Package/shadowsocksx-rules/install-common
	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_BIN) ./files/uci-defaults/luci-shadowsocks-rules $(1)/etc/uci-defaults/luci-shadowsocks-rules
	$(INSTALL_DIR) $(1)/usr/share/shadowsocks
	$(INSTALL_BIN) ./files/firewall.include $(1)/usr/share/shadowsocks/firewall.include
	$(INSTALL_DIR) $(1)/usr/bin
endef

define Package/shadowsocksx-rules-iptables/install
	$(call Package/shadowsocksx-rules/install-common,$(1))
	$(INSTALL_BIN) ./files/iptables/ss-rules $(1)/usr/bin/ss-rules
endef

define Package/shadowsocksx-rules-nftables/install
	$(call Package/shadowsocksx-rules/install-common,$(1))
	$(INSTALL_BIN) ./files/nftables/ss-rules $(1)/usr/bin/ss-rules
endef

$(eval $(call BuildPackage,shadowsocksx-rules-iptables))
$(eval $(call BuildPackage,shadowsocksx-rules-nftables))
