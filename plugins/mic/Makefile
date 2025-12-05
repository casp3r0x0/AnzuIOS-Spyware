THEOS_PACKAGE_SCHEME = rootless

TARGET = iphone:clang:14.5:14.0
ARCHS = arm64

include $(THEOS)/makefiles/common.mk

TOOL_NAME = micrecord

micrecord_FILES = main.m
micrecord_FRAMEWORKS = Foundation AVFoundation
micrecord_CFLAGS = -fobjc-arc
micrecord_INSTALL_PATH = /usr/local/bin
micrecord_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/tool.mk
