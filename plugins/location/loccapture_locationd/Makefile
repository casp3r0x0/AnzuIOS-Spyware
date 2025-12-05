TARGET := iphone:clang:14.5:14.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = locationd
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = LocCaptureLocationd

LocCaptureLocationd_FILES = Tweak.x
LocCaptureLocationd_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
LocCaptureLocationd_FRAMEWORKS = Foundation CoreLocation
LocCaptureLocationd_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/tweak.mk

