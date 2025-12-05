TARGET := iphone:clang:latest:14.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

TOOL_NAME = beacon

beacon_FILES = main.m
beacon_CFLAGS = -fobjc-arc
beacon_FRAMEWORKS = Foundation
beacon_INSTALL_PATH = /usr/local/bin
beacon_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/tool.mk
