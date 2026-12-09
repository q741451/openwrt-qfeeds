#
# Copyright (C) 2008-2018 OpenWrt.org
#
# This is free software, licensed under the GNU General Public License v2.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=basekeep
PKG_VERSION:=1.0.0
PKG_RELEASE:=1

PKG_LICENSE:=GPLv3
PKG_MAINTAINER:=

include $(INCLUDE_DIR)/package.mk

define Package/basekeep/Default
  TITLE:=basekeep
  SECTION:=utils
  CATEGORY:=Utilities
  PKGARCH:=all
  DEPENDS:=
endef

define Package/basekeep
$(call Package/basekeep/Default)
endef

define Package/basekeep/description
    Base keep configs for firmware update.
endef

define Package/basekeep/conffiles
/etc/basekeep/
endef

define Build/Configure
endef
define Build/Compile
endef


###### *************************************************************************

define Package/basekeep/install
	$(INSTALL_DIR)  $(1)/etc/basekeep
endef

$(eval $(call BuildPackage,basekeep))
