#
# Copyright (C) 2010-2026 OpenWrt.org
#
# This is free software, licensed under the GNU General Public License v2.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=mlocate
PKG_VERSION:=0.26
# Selects upstream release tag: v$(PKG_VERSION)-static.$(PKG_RELEASE)
PKG_RELEASE:=1

PKG_MAINTAINER:=q741451 <q741451@gmail.com>
PKG_LICENSE:=GPL-2.0-only

include $(INCLUDE_DIR)/package.mk

ifeq ($(ARCH),aarch64)
  MLOCATE_ARCH:=aarch64
else ifeq ($(ARCH),arm)
  MLOCATE_ARCH:=armv7-hf
else ifeq ($(ARCH),mips)
  MLOCATE_ARCH:=mips-sf
else ifeq ($(ARCH),mipsel)
  MLOCATE_ARCH:=mipsel-sf
else ifeq ($(ARCH),x86_64)
  MLOCATE_ARCH:=x86_64
endif

MLOCATE_FILE:=$(PKG_NAME)-$(PKG_VERSION)-$(PKG_RELEASE)-$(MLOCATE_ARCH).tar.gz

define Download/mlocate
  URL:=https://github.com/q741451/mlocate/releases/download/v$(PKG_VERSION)-static.$(PKG_RELEASE)/
  URL_FILE:=mlocate-$(MLOCATE_ARCH).tar.gz
  FILE:=$(MLOCATE_FILE)
  HASH:=skip
endef

define Package/mlocate
  TITLE:=mlocate
  SECTION:=utils
  CATEGORY:=Utilities
  URL:=https://github.com/q741451/mlocate
endef

define Package/mlocate/description
  Replace findutils and faster. Prebuilt static musl binaries from upstream GitHub releases.
endef

define Build/Compile
endef

ifneq ($(MLOCATE_ARCH),)

define Build/Prepare
	$(call Download,mlocate)
endef

define Package/mlocate/install
	$(INSTALL_DIR) $(1)/usr/bin $(1)/srv/var/mlocate $(1)/etc $(1)/lib/upgrade/keep.d
	$(TAR) -xzf $(DL_DIR)/$(MLOCATE_FILE) -C $(1)/usr/bin --strip-components=1 \
		mlocate-$(MLOCATE_ARCH)/locate \
		mlocate-$(MLOCATE_ARCH)/updatedb
	chmod 755 $(1)/usr/bin/locate $(1)/usr/bin/updatedb
	$(INSTALL_DATA) files/updatedb.conf $(1)/etc/updatedb.conf
	$(INSTALL_DATA) files/mlocate.upgrade $(1)/lib/upgrade/keep.d/mlocate
endef

else

define Build/Prepare
endef

define Package/mlocate/install
	true
endef

endif

$(eval $(call BuildPackage,mlocate))
