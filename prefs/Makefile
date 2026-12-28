TARGET := iphone:clang:latest:16.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = TbaoHTPNPrefs
TbaoHTPNPrefs_FILES = HTRootListController.m HTFontController.m HTColorController.m HTFilterController.m HTFontShared.m HTColorShared.m HTFilterShared.m
TbaoHTPNPrefs_CFLAGS = -fobjc-arc
TbaoHTPNPrefs_FRAMEWORKS = UIKit Foundation CoreGraphics CoreText UniformTypeIdentifiers
TbaoHTPNPrefs_LDFLAGS = -F$(CURDIR)/Frameworks -framework Preferences
TbaoHTPNPrefs_INSTALL_PATH = /Library/PreferenceBundles

include $(THEOS_MAKE_PATH)/bundle.mk
