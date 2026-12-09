#
# Copyright (C) 2008-2018 OpenWrt.org
#
# This is free software, licensed under the GNU General Public License v2.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=shadowsocksx-libev
PKG_VERSION:=3.3.5
# Also selects the upstream tag: v$(PKG_VERSION)-static.$(PKG_RELEASE)
PKG_RELEASE:=10

PKG_LICENSE:=GPL-3.0-only
PKG_MAINTAINER:=

include $(INCLUDE_DIR)/package.mk

# Map OpenWrt ARCH to upstream asset suffix.
# Architectures without an upstream build get an empty package.
ifeq ($(ARCH),aarch64)
  SS_ARCH:=aarch64
else ifeq ($(ARCH),arm)
  SS_ARCH:=armv7-hf
else ifeq ($(ARCH),mips)
  SS_ARCH:=mips-sf
else ifeq ($(ARCH),mipsel)
  SS_ARCH:=mipsel-sf
else ifeq ($(ARCH),x86_64)
  SS_ARCH:=x86_64
endif

SS_FILE:=$(PKG_NAME)-$(PKG_VERSION)-$(PKG_RELEASE)-$(SS_ARCH).tar.gz

define Download/shadowsocksx-libev
  URL:=https://github.com/q741451/shadowsocks-libev/releases/download/v$(PKG_VERSION)-static.$(PKG_RELEASE)/
  URL_FILE:=shadowsocks-libev-$(SS_ARCH).tar.gz
  FILE:=$(SS_FILE)
  HASH:=skip
endef

define Package/shadowsocksx-libev
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Lightweight Secured Socks5 Proxy
  URL:=https://github.com/shadowsocks/shadowsocks-libev
endef

define Package/shadowsocksx-libev/description
  Shadowsocksx-libev is a lightweight secured socks5 proxy for embedded devices and low end boxes.
endef

define Build/Compile
endef

ifneq ($(SS_ARCH),)

# Download must be the last line: it expands to make rules, not commands.
define Build/Prepare
	$(call Download,shadowsocksx-libev)
endef

define Package/shadowsocksx-libev/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(TAR) -xzf $(DL_DIR)/$(SS_FILE) -C $(1)/usr/bin --strip-components=1 \
		shadowsocks-libev-$(SS_ARCH)/ss-redir \
		shadowsocks-libev-$(SS_ARCH)/ss-tunnel
endef

else

define Build/Prepare
endef

# Must be non-empty, otherwise no package is generated.
define Package/shadowsocksx-libev/install
	true
endef

endif

$(eval $(call BuildPackage,shadowsocksx-libev))
