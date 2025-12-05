TARGET := iphone:clang:14.5:14.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = mediaserverd
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = CamCaptureMediaserverd

CamCaptureMediaserverd_FILES = Tweak.x
CamCaptureMediaserverd_FRAMEWORKS = UIKit Foundation AVFoundation CoreMedia CoreVideo AudioToolbox
CamCaptureMediaserverd_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/tweak.mk
