#
# Copyright (C) 2008-2018 OpenWrt.org
#
# This is free software, licensed under the GNU General Public License v2.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=easydeamon
PKG_VERSION:=1.0.0
PKG_RELEASE:=1

PKG_LICENSE:=GPLv3
PKG_MAINTAINER:=

include $(INCLUDE_DIR)/package.mk

define Package/easydeamon/Default
  TITLE:=easydeamon
  SECTION:=utils
  CATEGORY:=Utilities
  PKGARCH:=all
  DEPENDS:=
endef

define Package/easydeamon
$(call Package/easydeamon/Default)
endef

define Package/easydeamon/description
    Easy deamon watch script.
endef

define Build/Configure
endef
define Build/Compile
endef

define Package/easydeamon/conffiles
/etc/config/easydeamon
endef

###### *************************************************************************

define Package/easydeamon/install
	$(INSTALL_DIR)  $(1)/usr/bin $(1)/etc/config $(1)/etc/init.d
	$(INSTALL_BIN) files/easydeamon.sh $(1)/usr/bin/
	$(INSTALL_BIN) files/edcontroller.sh $(1)/usr/bin/
	$(INSTALL_BIN) files/easydeamon.init $(1)/etc/init.d/easydeamon
	$(INSTALL_CONF) files/easydeamon.config $(1)/etc/config/easydeamon
endef

$(eval $(call BuildPackage,easydeamon))
