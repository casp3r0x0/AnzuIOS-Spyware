DEBUG=0
FINALPACKAGE=1

# For rootless jailbreak (iOS 15+)
THEOS_PACKAGE_SCHEME = rootless

# Target iOS version
TARGET = iphone:14.5:14.5
ARCHS = arm64

# Set your device IP if needed for installation
# THEOS_DEVICE_IP = 192.168.0.9 -p 2222

include $(THEOS)/makefiles/common.mk

TOOL_NAME = screenshot

$(TOOL_NAME)_FILES = screenshot.mm
$(TOOL_NAME)_FRAMEWORKS = IOSurface IOKit CoreGraphics Foundation ImageIO MobileCoreServices
$(TOOL_NAME)_PRIVATE_FRAMEWORKS = IOMobileFramebuffer IOSurface
$(TOOL_NAME)_CFLAGS = -w
$(TOOL_NAME)_CODESIGN_FLAGS = "-Sentitlements.plist"
$(TOOL_NAME)_INSTALL_PATH = /usr/bin

include $(THEOS_MAKE_PATH)/tool.mk
