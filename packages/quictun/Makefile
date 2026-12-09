#
# Copyright (C) 2008-2018 OpenWrt.org
#
# This is free software, licensed under the GNU General Public License v2.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=quictun
PKG_VERSION:=0.9.27
PKG_RELEASE:=1

PKG_LICENSE:=GPL-3.0-only
PKG_MAINTAINER:=

include $(INCLUDE_DIR)/package.mk

# Map OpenWrt ARCH to upstream asset suffix.
# Architectures without an upstream build (e.g. mips) get an empty package.
ifeq ($(ARCH),aarch64)
  QUICTUN_ARCH:=arm64
else ifeq ($(ARCH),arm)
  QUICTUN_ARCH:=armv7
else ifeq ($(ARCH),mipsel)
  QUICTUN_ARCH:=mipsel
else ifeq ($(ARCH),riscv64)
  QUICTUN_ARCH:=riscv64
else ifeq ($(ARCH),i386)
  QUICTUN_ARCH:=x86
else ifeq ($(ARCH),x86_64)
  QUICTUN_ARCH:=x86_64
endif

QUICTUN_FILE:=$(PKG_NAME)-client-$(PKG_VERSION)-$(QUICTUN_ARCH)

define Download/quictun
  URL:=https://github.com/q741451/quictun/releases/download/v$(PKG_VERSION)/
  URL_FILE:=quictun_client-linux-$(QUICTUN_ARCH)
  FILE:=$(QUICTUN_FILE)
  HASH:=skip
endef

define Package/quictun
  SECTION:=net
  CATEGORY:=Network
  TITLE:=QUIC based tunnel client
  URL:=https://github.com/q741451/quictun
endef

define Package/quictun/description
  quictun client. Prebuilt binary fetched from upstream GitHub releases.
endef

define Build/Compile
endef

ifneq ($(QUICTUN_ARCH),)

# Download must be the last line: it expands to make rules, not commands.
define Build/Prepare
	$(call Download,quictun)
endef

define Package/quictun/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(DL_DIR)/$(QUICTUN_FILE) $(1)/usr/sbin/quictun
endef

else

define Build/Prepare
endef

# Must be non-empty, otherwise no package is generated.
define Package/quictun/install
	true
endef

endif

$(eval $(call BuildPackage,quictun))
