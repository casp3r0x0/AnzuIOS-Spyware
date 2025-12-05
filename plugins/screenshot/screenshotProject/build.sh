#!/bin/bash
# Build script for screenshot CLI tool

echo "Building screenshot tool..."

# Clean previous build
make clean

# Build the tool
make

if [ $? -eq 0 ]; then
    echo ""
    echo "✓ Build successful!"
    echo ""
    echo "Binary location: .theos/obj/debug/screenshot"
    echo ""
    echo "To install on device:"
    echo "  make package install"
    echo ""
    echo "Or manually:"
    echo "  scp .theos/obj/debug/screenshot root@YOUR_DEVICE_IP:/usr/bin/"
    echo "  ssh root@YOUR_DEVICE_IP 'chmod +x /usr/bin/screenshot'"
    echo ""
    echo "Usage on device:"
    echo "  screenshot output.png"
else
    echo ""
    echo "✗ Build failed!"
    exit 1
fi
