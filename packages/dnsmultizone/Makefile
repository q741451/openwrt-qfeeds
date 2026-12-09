#
# Copyright (C) 2008-2018 OpenWrt.org
#
# This is free software, licensed under the GNU General Public License v2.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=dnsmultizone
PKG_VERSION:=1.1.5
PKG_RELEASE:=1

PKG_LICENSE:=GPL-3.0-only
PKG_MAINTAINER:=

include $(INCLUDE_DIR)/package.mk

# Map OpenWrt ARCH to upstream asset suffix.
# Architectures without an upstream build get an empty package.
ifeq ($(ARCH),aarch64)
  DNSMULTIZONE_ARCH:=aarch64
else ifeq ($(ARCH),arm)
  DNSMULTIZONE_ARCH:=armv7-hf
else ifeq ($(ARCH),mips)
  DNSMULTIZONE_ARCH:=mips-sf
else ifeq ($(ARCH),mipsel)
  DNSMULTIZONE_ARCH:=mipsel-sf
else ifeq ($(ARCH),x86_64)
  DNSMULTIZONE_ARCH:=x86_64
endif

DNSMULTIZONE_FILE:=$(PKG_NAME)-$(PKG_VERSION)-$(DNSMULTIZONE_ARCH)

define Download/dnsmultizone
  URL:=https://github.com/q741451/dnsmultizone/releases/download/v$(PKG_VERSION)/
  URL_FILE:=dnsmultizone-linux-$(DNSMULTIZONE_ARCH)
  FILE:=$(DNSMULTIZONE_FILE)
  HASH:=skip
endef

define Package/dnsmultizone
  SECTION:=net
  CATEGORY:=Network
  TITLE:=dnsmultizone
  URL:=https://github.com/q741451/dnsmultizone
endef

define Package/dnsmultizone/description
  dnsmultizone. Prebuilt binary fetched from upstream GitHub releases.
endef

define Build/Compile
endef

ifneq ($(DNSMULTIZONE_ARCH),)

# Download must be the last line: it expands to make rules, not commands.
define Build/Prepare
	$(call Download,dnsmultizone)
endef

define Package/dnsmultizone/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(DL_DIR)/$(DNSMULTIZONE_FILE) $(1)/usr/sbin/dnsmultizone
endef

else

define Build/Prepare
endef

# Must be non-empty, otherwise no package is generated.
define Package/dnsmultizone/install
	true
endef

endif

$(eval $(call BuildPackage,dnsmultizone))
