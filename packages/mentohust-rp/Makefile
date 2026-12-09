#
# Copyright (C) 2006-2026 OpenWrt.org
#
# This is free software, licensed under the GNU General Public License v3.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=mentohust-rp
PKG_VERSION:=0.3.4
# Selects upstream release tag: v$(PKG_VERSION)-static.$(PKG_RELEASE)
PKG_RELEASE:=1

PKG_MAINTAINER:=q741451 <q741451@gmail.com>
PKG_LICENSE:=GPL-3.0-only

include $(INCLUDE_DIR)/package.mk

ifeq ($(ARCH),aarch64)
  MENTOHUST_ARCH:=aarch64
else ifeq ($(ARCH),arm)
  MENTOHUST_ARCH:=armv7-hf
else ifeq ($(ARCH),mips)
  MENTOHUST_ARCH:=mips-sf
else ifeq ($(ARCH),mipsel)
  MENTOHUST_ARCH:=mipsel-sf
else ifeq ($(ARCH),x86_64)
  MENTOHUST_ARCH:=x86_64
endif

MENTOHUST_FILE:=$(PKG_NAME)-$(PKG_VERSION)-$(PKG_RELEASE)-$(MENTOHUST_ARCH).tar.gz

define Download/mentohust-rp
  URL:=https://github.com/q741451/mentohust-rp/releases/download/v$(PKG_VERSION)-static.$(PKG_RELEASE)/
  URL_FILE:=mentohust-rp-$(MENTOHUST_ARCH).tar.gz
  FILE:=$(MENTOHUST_FILE)
  HASH:=skip
endef

define Package/mentohust-rp
  SECTION:=net
  CATEGORY:=Network
  TITLE:=mentohust-rp
  URL:=https://github.com/q741451/mentohust-rp
endef

define Package/mentohust-rp/description
  mentohust-rp static musl build fetched from upstream GitHub releases.
endef

define Build/Compile
endef

ifneq ($(MENTOHUST_ARCH),)

define Build/Prepare
	$(call Download,mentohust-rp)
endef

define Package/mentohust-rp/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(TAR) -xzf $(DL_DIR)/$(MENTOHUST_FILE) -C $(1)/usr/sbin --strip-components=1 \
		mentohust-rp-$(MENTOHUST_ARCH)/mentohust
	chmod 755 $(1)/usr/sbin/mentohust
endef

else

define Build/Prepare
endef

define Package/mentohust-rp/install
	true
endef

endif

$(eval $(call BuildPackage,mentohust-rp))
