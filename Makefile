TARGET := iphone:clang:latest:14.0
ARCHS := arm64 arm64e
INSTALL_TARGET_PROCESSES := Aweme
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = DYPublishInfo
DYPublishInfo_FILES = src/DYPublishInfo.xm src/DKPublishRegion.m src/DKPublishRegionTable.m
DYPublishInfo_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
DYPublishInfo_FRAMEWORKS = UIKit Foundation
DYPublishInfo_LIBRARIES = substrate
include $(THEOS_MAKE_PATH)/tweak.mk

BUNDLE_NAME = DYPublishInfoPrefs
DYPublishInfoPrefs_FILES = prefs/DYPublishInfoPrefs.m
DYPublishInfoPrefs_INSTALL_PATH = /Library/PreferenceBundles
DYPublishInfoPrefs_FRAMEWORKS = UIKit
DYPublishInfoPrefs_PRIVATE_FRAMEWORKS = Preferences
include $(THEOS_MAKE_PATH)/bundle.mk

after-install::
	install.exec "killall -9 Aweme || true"

after-stage::
	mkdir -p "$(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences"
	cp DYPublishInfoPrefs.plist "$(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/DYPublishInfoPrefs.plist"
