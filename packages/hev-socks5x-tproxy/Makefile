#
# Copyright (C) 2008-2018 OpenWrt.org
#
# This is free software, licensed under the GNU General Public License v2.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=hev-socks5x-tproxy
PKG_VERSION:=2.15.0
PKG_RELEASE:=1

PKG_LICENSE:=MIT
PKG_MAINTAINER:=

include $(INCLUDE_DIR)/package.mk

# Map OpenWrt ARCH to upstream asset suffix.
# Architectures without an upstream build get an empty package.
ifeq ($(ARCH),aarch64)
  HEV_ARCH:=arm64
else ifeq ($(ARCH),arm)
  HEV_ARCH:=arm32v7hf
else ifeq ($(ARCH),mips)
  HEV_ARCH:=mips32sf
else ifeq ($(ARCH),mipsel)
  HEV_ARCH:=mips32elsf
else ifeq ($(ARCH),riscv64)
  HEV_ARCH:=riscv64
else ifeq ($(ARCH),i386)
  HEV_ARCH:=i686
else ifeq ($(ARCH),x86_64)
  HEV_ARCH:=x86_64
endif

HEV_FILE:=$(PKG_NAME)-$(PKG_VERSION)-$(HEV_ARCH)

define Download/hev-socks5x-tproxy
  URL:=https://github.com/heiher/hev-socks5-tproxy/releases/download/$(PKG_VERSION)/
  URL_FILE:=hev-socks5-tproxy-linux-$(HEV_ARCH)
  FILE:=$(HEV_FILE)
  HASH:=skip
endef

define Package/hev-socks5x-tproxy
  SECTION:=net
  CATEGORY:=Network
  TITLE:=SOCKS5 transparent proxy
  URL:=https://github.com/heiher/hev-socks5-tproxy
endef

define Package/hev-socks5x-tproxy/description
  hev-socks5-tproxy transparent proxy. Prebuilt binary fetched from upstream GitHub releases.
endef

define Build/Compile
endef

ifneq ($(HEV_ARCH),)

# Download must be the last line: it expands to make rules, not commands.
define Build/Prepare
	$(call Download,hev-socks5x-tproxy)
endef

define Package/hev-socks5x-tproxy/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(DL_DIR)/$(HEV_FILE) $(1)/usr/sbin/hev-socks5-tproxy
endef

else

define Build/Prepare
endef

# Must be non-empty, otherwise no package is generated.
define Package/hev-socks5x-tproxy/install
	true
endef

endif

$(eval $(call BuildPackage,hev-socks5x-tproxy))
