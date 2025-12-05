TARGET := iphone:clang:14.5:14.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

TOOL_NAME = loccapture

loccapture_FILES = main.mm
loccapture_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
loccapture_CODESIGN_FLAGS = -Sentitlements.plist
loccapture_INSTALL_PATH = /var/jb/usr/bin
loccapture_FRAMEWORKS = Foundation

include $(THEOS_MAKE_PATH)/tool.mk
