include $(TOPDIR)/rules.mk

PKG_NAME:=wan-manager
PKG_VERSION:=1.0
PKG_RELEASE:=1

include $(INCLUDE_DIR)/package.mk

define Package/wan-manager
        DEPENDS:=+lua +libubus-lua +libuci-lua +luasocket +libubox-lua
        SECTION:=utils
        CATEGORY:=Utilities
        TITLE:=WAN interface manager
endef

define Package/wan-manager/conffiles
/etc/config/wan-manager
endef

define Build/Compile
endef

define Package/wan-manager/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) ./files/wan-manager.lua $(1)/usr/bin/wan-manager
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/wan-manager.init $(1)/etc/init.d/wan-manager
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/wan-manager.config $(1)/etc/config/wan-manager
	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_BIN) ./files/wan-manager.defaults $(1)/etc/uci-defaults/99-wan-manager
endef

$(eval $(call BuildPackage,wan-manager))
