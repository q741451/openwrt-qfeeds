#
# Copyright (C) 2008-2018 OpenWrt.org
#
# This is free software, licensed under the GNU General Public License v2.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=findfile
PKG_VERSION:=1.0.0
PKG_RELEASE:=2

PKG_LICENSE:=GPLv3
PKG_MAINTAINER:=

include $(INCLUDE_DIR)/package.mk

define Package/findfile/Default
  TITLE:=findfile
  SECTION:=utils
  CATEGORY:=Utilities
  DEPENDS:=+mlocate
endef

define Package/findfile
$(call Package/findfile/Default)
endef

define Package/findfile/description
    Web Server for mlocate by uhttpd.
endef

define Package/findfile/conffiles
/etc/httpd.conf
endef

###### *************************************************************************

TARGET_CFLAGS += -fno-pie -ffunction-sections -fdata-sections -fno-asynchronous-unwind-tables
TARGET_LDFLAGS += -no-pie -static -Wl,--gc-sections

define Package/findfile/install
	$(INSTALL_DIR)  $(1)/etc $(1)/www/cgi-bin $(1)/www/find-file/css $(1)/lib/upgrade/keep.d
	$(INSTALL_CONF) files/httpd.conf $(1)/etc/httpd.conf
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/find $(1)/www/cgi-bin
	$(INSTALL_DATA) files/find-file/index.html $(1)/www/find-file/index.html
	$(INSTALL_DATA) files/find-file/css/bootstrap-3.3.7.min.css $(1)/www/find-file/css/bootstrap-3.3.7.min.css
	$(INSTALL_DATA) files/find-file/css/bootstrap-theme-3.3.7.min.css $(1)/www/find-file/css/bootstrap-theme-3.3.7.min.css
	$(INSTALL_DATA) files/findfile.upgrade $(1)/lib/upgrade/keep.d/findfile
endef

$(eval $(call BuildPackage,findfile))
