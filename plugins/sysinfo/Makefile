TARGET := iphone:clang:latest:14.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

TOOL_NAME = sysinfo

sysinfo_FILES = main.m
sysinfo_CFLAGS = -fobjc-arc -Wno-error=deprecated-declarations
sysinfo_FRAMEWORKS = Foundation UIKit CoreTelephony
sysinfo_LDFLAGS = -lMobileGestalt
sysinfo_CODESIGN_FLAGS = -Sentitlements.plist
sysinfo_INSTALL_PATH = /usr/local/bin

include $(THEOS_MAKE_PATH)/tool.mk
