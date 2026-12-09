#
# Copyright (C) 2008-2018 OpenWrt.org
#
# This is free software, licensed under the GNU General Public License v2.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=intraportmap
PKG_VERSION:=0.15.0
PKG_RELEASE:=1

PKG_LICENSE:=GPL-3.0-only
PKG_MAINTAINER:=

include $(INCLUDE_DIR)/package.mk

# Map OpenWrt ARCH to upstream asset suffix.
# Architectures without an upstream build get an empty package.
ifeq ($(ARCH),aarch64)
  INTRAPORTMAP_ARCH:=aarch64-linux-musl
else ifeq ($(ARCH),arm)
  INTRAPORTMAP_ARCH:=arm-linux-musleabi
else ifeq ($(ARCH),mips)
  INTRAPORTMAP_ARCH:=mips-linux-muslsf
else ifeq ($(ARCH),mipsel)
  INTRAPORTMAP_ARCH:=mipsel-linux-muslsf
else ifeq ($(ARCH),mips64)
  INTRAPORTMAP_ARCH:=mips64-linux-musl
else ifeq ($(ARCH),i386)
  INTRAPORTMAP_ARCH:=i686-linux-musl
else ifeq ($(ARCH),x86_64)
  INTRAPORTMAP_ARCH:=x86_64-linux-musl
endif

INTRAPORTMAP_FILE:=$(PKG_NAME)-$(PKG_VERSION)-$(INTRAPORTMAP_ARCH).tar.gz

define Download/intraportmap
  URL:=https://github.com/q741451/intraportmap/releases/download/v$(PKG_VERSION)/
  URL_FILE:=intraportmap-$(INTRAPORTMAP_ARCH).tar.gz
  FILE:=$(INTRAPORTMAP_FILE)
  HASH:=skip
endef

define Package/intraportmap
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Intranet port mapping
  URL:=https://github.com/q741451/intraportmap
endef

define Package/intraportmap/description
  Intranet port mapping. Prebuilt binary fetched from upstream GitHub releases.
endef

define Build/Compile
endef

ifneq ($(INTRAPORTMAP_ARCH),)

# Download must be the last line: it expands to make rules, not commands.
define Build/Prepare
	$(call Download,intraportmap)
endef

define Package/intraportmap/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(TAR) -xzf $(DL_DIR)/$(INTRAPORTMAP_FILE) -C $(1)/usr/sbin intraportmap
endef

else

define Build/Prepare
endef

# Must be non-empty, otherwise no package is generated.
define Package/intraportmap/install
	true
endef

endif

$(eval $(call BuildPackage,intraportmap))
