include $(TOPDIR)/rules.mk

PKG_NAME:=mentohust
PKG_VERSION:=0.4.0
PKG_RELEASE:=1

PKG_LICENSE:=GPL-3.0-only
PKG_MAINTAINER:=z0z0r4 <z0z0r4@outlook.com>

include $(INCLUDE_DIR)/package.mk

define Package/mentohust
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Captive Portals
  TITLE:=Ruijie V4 & Cernet 802.1X Supplicant
  URL:=https://github.com/z0z0r4/mentohust
  DEPENDS:=+libpcap
endef

define Package/mentohust/description
  Modernized MentoHUST 802.1X supplicant supporting Ruijie V2/V3/V4 (--service),
  Cernet authentication, built-in GBK-to-UTF8 conversion (no libiconv required),
  and native OpenWrt procd auto-reconnect supervision.
endef

define Package/mentohust/conffiles
/etc/config/mentohust
/etc/mentohust.conf
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)/src
	if [ -d ./src ]; then \
		$(CP) ./src/* $(PKG_BUILD_DIR)/src/; \
		$(CP) ./Makefile.standalone $(PKG_BUILD_DIR)/Makefile; \
	else \
		$(CP) $(CURDIR)/../../src/* $(PKG_BUILD_DIR)/src/; \
		$(CP) $(CURDIR)/../../Makefile $(PKG_BUILD_DIR)/Makefile; \
	fi
endef

define Build/Compile
	$(MAKE) -C $(PKG_BUILD_DIR) \
		CC="$(TARGET_CC)" \
		CFLAGS="$(TARGET_CFLAGS) $(TARGET_CPPFLAGS)" \
		LDFLAGS="$(TARGET_LDFLAGS)" \
		VERSION="$(PKG_VERSION)" \
		PCAP_MODE=direct
endef

define Package/mentohust/install
	$(INSTALL_DIR) $(1)/usr/sbin $(1)/usr/bin $(1)/etc/config $(1)/etc/init.d $(1)/etc/hotplug.d/iface
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/mentohust $(1)/usr/sbin/mentohust
	ln -sf /usr/sbin/mentohust $(1)/usr/bin/mentohust
	$(INSTALL_BIN) ./files/mentohust.init $(1)/etc/init.d/mentohust
	$(INSTALL_CONF) ./files/mentohust.config $(1)/etc/config/mentohust
	$(INSTALL_BIN) ./files/99-mentohust.hotplug $(1)/etc/hotplug.d/iface/99-mentohust
endef

$(eval $(call BuildPackage,mentohust))
