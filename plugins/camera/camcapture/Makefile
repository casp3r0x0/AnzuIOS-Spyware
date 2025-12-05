DEBUG=0
FINALPACKAGE=1

THEOS_PACKAGE_SCHEME = rootless

TARGET = iphone:clang:14.5:14.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

TOOL_NAME = camcapture
$(TOOL_NAME)_FILES = main.mm
$(TOOL_NAME)_FRAMEWORKS = Foundation
$(TOOL_NAME)_CFLAGS = -fobjc-arc -w -fno-objc-arc-exceptions
$(TOOL_NAME)_CCFLAGS = -std=gnu++11 -fno-objc-arc-exceptions
$(TOOL_NAME)_OBJCCFLAGS = -std=gnu++11 -fobjc-arc -fno-objc-arc-exceptions -fno-modules
$(TOOL_NAME)_LDFLAGS = -lc++
$(TOOL_NAME)_INSTALL_PATH = /var/jb/usr/bin

include $(THEOS_MAKE_PATH)/tool.mk

after-install::
	install.exec "chmod +x /var/jb/usr/bin/camcapture"
