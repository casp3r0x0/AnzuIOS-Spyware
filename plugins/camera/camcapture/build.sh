#!/bin/bash

# Build script for camcapture
# This script helps build the project with Theos

set -e

echo "================================"
echo "Camera Capture CLI - Build Script"
echo "================================"
echo ""

# Check if THEOS is set
if [ -z "$THEOS" ]; then
    echo "Error: THEOS environment variable is not set!"
    echo "Please set it to your Theos installation path."
    echo "Example: export THEOS=/opt/theos"
    exit 1
fi

echo "THEOS path: $THEOS"
echo ""

# Clean previous builds
echo "Cleaning previous builds..."
make clean 2>/dev/null || true
echo ""

# Build the project
echo "Building camcapture..."
make

if [ $? -eq 0 ]; then
    echo ""
    echo "✅ Build successful!"
    echo ""
    
    # Package
    echo "Creating package..."
    make package
    
    if [ $? -eq 0 ]; then
        echo ""
        echo "✅ Package created successfully!"
        echo ""
        echo "Package location:"
        ls -lh packages/*.deb 2>/dev/null || echo "No package found in packages/"
        echo ""
        echo "To install on device:"
        echo "1. Transfer: scp packages/*.deb root@<device-ip>:/var/mobile/"
        echo "2. Install: ssh root@<device-ip> 'dpkg -i /var/mobile/camcapture_*.deb'"
        echo ""
        echo "Or use: make do (if device is configured)"
    else
        echo ""
        echo "❌ Packaging failed!"
        exit 1
    fi
else
    echo ""
    echo "❌ Build failed!"
    exit 1
fi
