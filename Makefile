TARGET := iphone:clang:latest:16.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = rootless
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = TbaoHTPN
TbaoHTPN_FILES = Tweak.m HTStore.m HTPanel.m HTClock.m HTLunar.m HTFont.m HTColor.m HTSkin.m HTLiquid.m HTFilter.m
TbaoHTPN_CFLAGS = -fobjc-arc
TbaoHTPN_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore CoreText

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
