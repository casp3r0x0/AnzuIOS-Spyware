#!/bin/bash

# Build script for loccapture locationd tweak

echo "🔨 Building loccapture locationd tweak..."
echo ""

# Clean previous build
echo "🧹 Cleaning previous build..."
make clean

# Build the package
echo "📦 Building package..."
make package

# Check if build succeeded
if [ $? -eq 0 ]; then
    echo ""
    echo "✅ Build successful!"
    echo ""
    echo "📦 Package created in packages/"
    ls -lh packages/*.deb 2>/dev/null
    echo ""
    echo "To install on device:"
    echo "  scp packages/*.deb root@<device-ip>:/var/mobile/"
    echo "  ssh root@<device-ip> 'dpkg -i /var/mobile/*.deb'"
    echo "  ssh root@<device-ip> 'killall -9 locationd'"
else
    echo ""
    echo "❌ Build failed!"
    exit 1
fi
