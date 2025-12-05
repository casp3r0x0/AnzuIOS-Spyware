#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <Foundation/Foundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <ImageIO/ImageIO.h>
#include <MobileCoreServices/MobileCoreServices.h>

// IOSurface and IOMobileFramebuffer declarations
typedef void *IOMobileFramebufferRef;
typedef struct __IOSurface *IOSurfaceRef;
typedef void *IOSurfaceAcceleratorRef;
typedef uint32_t IOSurfaceID;
typedef kern_return_t IOReturn;
typedef IOReturn IOMobileFramebufferReturn;
typedef uint32_t io_service_t;
typedef io_service_t IOMobileFramebufferService;

extern const CFStringRef kIOSurfaceWidth;
extern const CFStringRef kIOSurfaceHeight;
extern const CFStringRef kIOSurfaceBytesPerRow;
extern const CFStringRef kIOSurfaceBytesPerElement;
extern const CFStringRef kIOSurfacePixelFormat;
extern const CFStringRef kIOSurfaceAllocSize;
extern CFStringRef kIOSurfaceMemoryRegion;

// IOSurface functions
extern "C" IOSurfaceRef IOSurfaceCreate(CFDictionaryRef properties);
extern "C" size_t IOSurfaceGetWidth(IOSurfaceRef buffer);
extern "C" size_t IOSurfaceGetHeight(IOSurfaceRef buffer);
extern "C" size_t IOSurfaceGetBytesPerRow(IOSurfaceRef buffer);
extern "C" size_t IOSurfaceGetAllocSize(IOSurfaceRef buffer);
extern "C" void *IOSurfaceGetBaseAddress(IOSurfaceRef buffer);
extern "C" uint32_t IOSurfaceGetPixelFormat(IOSurfaceRef buffer);
extern "C" int IOSurfaceLock(IOSurfaceRef surface, uint32_t options, uint32_t *seed);
extern "C" int IOSurfaceUnlock(IOSurfaceRef surface, uint32_t options, uint32_t *seed);

// IOSurfaceAccelerator functions
extern "C" int IOSurfaceAcceleratorCreate(CFAllocatorRef allocator, int type, IOSurfaceAcceleratorRef *accel);
// Note: Despite the parameter names in some headers, the actual order is (accelerator, source, dest, ...)
// This is confirmed by screendump usage: IOSurfaceAcceleratorTransferSurface(accelerator, screenSurface, static_buffer, ...)
extern "C" unsigned int IOSurfaceAcceleratorTransferSurface(IOSurfaceAcceleratorRef accelerator, IOSurfaceRef src, IOSurfaceRef dst, void *, void *, void *, void *);

// IOMobileFramebuffer functions
extern "C" IOMobileFramebufferReturn IOMobileFramebufferGetMainDisplay(IOMobileFramebufferRef *pointer);
extern "C" IOMobileFramebufferReturn IOMobileFramebufferGetLayerDefaultSurface(IOMobileFramebufferRef pointer, int surface, IOSurfaceRef *buffer);
extern "C" IOMobileFramebufferReturn IOMobileFramebufferCopyLayerDisplayedSurface(IOMobileFramebufferRef pointer, int surface, IOSurfaceRef *buffer);
extern "C" void IOMobileFramebufferGetDisplaySize(IOMobileFramebufferRef connect, CGSize *size);
extern "C" IOMobileFramebufferReturn IOMobileFramebufferOpen(IOMobileFramebufferService service, mach_port_t owningTask, unsigned int type, IOMobileFramebufferRef *pointer);

// IOKit functions
extern "C" CFMutableDictionaryRef IOServiceMatching(const char *name);
extern "C" const mach_port_t kIOMasterPortDefault;
extern "C" io_service_t IOServiceGetMatchingService(mach_port_t masterPort, CFDictionaryRef matching);
extern "C" mach_port_t mach_task_self(void);

void printUsage(const char *progName) {
    printf("Usage: %s <output.png>\n", progName);
    printf("Captures a screenshot and saves it as a PNG file.\n");
    printf("\nExample:\n");
    printf("  %s screenshot.png\n", progName);
}

bool saveScreenshotToPNG(IOSurfaceRef surface, const char *filename) {
    if (!surface) {
        fprintf(stderr, "Error: Invalid surface\n");
        return false;
    }
    
    // Get surface properties
    size_t width = IOSurfaceGetWidth(surface);
    size_t height = IOSurfaceGetHeight(surface);
    uint32_t pixelFormat = IOSurfaceGetPixelFormat(surface);
    
    printf("Screen dimensions: %zu x %zu\n", width, height);
    printf("Pixel format: 0x%08x\n", pixelFormat);
    
    // Create IOSurfaceAccelerator for format conversion
    IOSurfaceAcceleratorRef accelerator = NULL;
    int accelRet = IOSurfaceAcceleratorCreate(kCFAllocatorDefault, 0, &accelerator);
    
    if (accelRet != 0 || !accelerator) {
        fprintf(stderr, "Error: Could not create IOSurfaceAccelerator (error: %d)\n", accelRet);
        return false;
    }
    
    printf("Created IOSurfaceAccelerator\n");
    
    // Create a destination surface with standard BGRA format - match screendump exactly
    size_t byte_per_pixel = 4;
    
    // Use the exact same format as screendump with PurpleEDRAM
    IOSurfaceRef destSurface = IOSurfaceCreate((CFDictionaryRef)[NSDictionary dictionaryWithObjectsAndKeys:
        @"PurpleEDRAM", kIOSurfaceMemoryRegion,
        [NSNumber numberWithInt:byte_per_pixel*width], kIOSurfaceBytesPerRow,
        [NSNumber numberWithInt:byte_per_pixel], kIOSurfaceBytesPerElement,
        [NSNumber numberWithInt:width], kIOSurfaceWidth,
        [NSNumber numberWithInt:height], kIOSurfaceHeight,
        [NSNumber numberWithInt:'BGRA'], kIOSurfacePixelFormat,
        [NSNumber numberWithInt:(width*height*byte_per_pixel)], kIOSurfaceAllocSize,
    nil]);
    
    if (!destSurface) {
        fprintf(stderr, "Error: Could not create destination surface\n");
        CFRelease(accelerator);
        return false;
    }
    
    printf("Created destination surface: %zu x %zu, BGRA format\n", 
           IOSurfaceGetWidth(destSurface), IOSurfaceGetHeight(destSurface));
    printf("Converting surface format...\n");
    
    // Transfer and convert the surface (source, dest)
    // Same order as screendump: IOSurfaceAcceleratorTransferSurface(accelerator, screenSurface, static_buffer, ...)
    unsigned int ret = IOSurfaceAcceleratorTransferSurface(accelerator, surface, destSurface, NULL, NULL, NULL, NULL);
    
    if (ret != 0) {
        fprintf(stderr, "Error: Surface transfer failed (error: %u)\n", ret);
        CFRelease(destSurface);
        CFRelease(accelerator);
        return false;
    }
    
    // Lock the destination surface for reading
    uint32_t seed = 0;
    IOSurfaceLock(destSurface, 1, &seed); // 1 = kIOSurfaceLockReadOnly
    
    void *baseAddress = IOSurfaceGetBaseAddress(destSurface);
    size_t bytesPerRow = IOSurfaceGetBytesPerRow(destSurface);
    
    if (!baseAddress) {
        fprintf(stderr, "Error: Could not get base address\n");
        IOSurfaceUnlock(destSurface, 1, &seed);
        CFRelease(destSurface);
        CFRelease(accelerator);
        return false;
    }
    
    // Create a CGBitmapContext from the converted surface
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(
        baseAddress,
        width,
        height,
        8,
        bytesPerRow,
        colorSpace,
        kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little // BGRA format
    );
    
    if (!context) {
        fprintf(stderr, "Error: Could not create bitmap context\n");
        CGColorSpaceRelease(colorSpace);
        IOSurfaceUnlock(surface, 1, &seed);
        return false;
    }
    
    // Create a CGImage from the context
    CGImageRef image = CGBitmapContextCreateImage(context);
    
    // Save to file
    CFStringRef path = CFStringCreateWithCString(NULL, filename, kCFStringEncodingUTF8);
    CFURLRef url = CFURLCreateWithFileSystemPath(NULL, path, kCFURLPOSIXPathStyle, false);
    
    // Use CFSTR for PNG UTI (public.png)
    CGImageDestinationRef destination = CGImageDestinationCreateWithURL(url, CFSTR("public.png"), 1, NULL);
    bool success = false;
    
    if (destination) {
        CGImageDestinationAddImage(destination, image, NULL);
        success = CGImageDestinationFinalize(destination);
        CFRelease(destination);
    }
    
    // Cleanup
    if (success) {
        printf("Screenshot saved to: %s\n", filename);
    } else {
        fprintf(stderr, "Error: Failed to save image to %s\n", filename);
    }
    
    CFRelease(url);
    CFRelease(path);
    CGImageRelease(image);
    CGContextRelease(context);
    CGColorSpaceRelease(colorSpace);
    IOSurfaceUnlock(destSurface, 1, &seed);
    CFRelease(destSurface);
    CFRelease(accelerator);
    
    return success;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        // Parse command line arguments
        if (argc != 2) {
            printUsage(argv[0]);
            return 1;
        }
        
        const char *outputFile = argv[1];
        
        // Validate output filename
        if (strlen(outputFile) == 0) {
            fprintf(stderr, "Error: Invalid output filename\n");
            printUsage(argv[0]);
            return 1;
        }
        
        printf("Capturing screenshot...\n");
        
        // Get the main display framebuffer
        IOMobileFramebufferRef framebufferConnection = NULL;
        IOMobileFramebufferReturn ret = IOMobileFramebufferGetMainDisplay(&framebufferConnection);
        
        // If direct access fails, try opening via IOKit service matching
        if (ret != 0 || !framebufferConnection) {
            printf("Direct access failed, trying IOKit service matching...\n");
            
            CFMutableDictionaryRef matching = IOServiceMatching("IOMobileFramebuffer");
            io_service_t service = IOServiceGetMatchingService(kIOMasterPortDefault, matching);
            
            if (service) {
                ret = IOMobileFramebufferOpen(service, mach_task_self(), 0, &framebufferConnection);
                if (ret != 0 || !framebufferConnection) {
                    fprintf(stderr, "Error: Could not open framebuffer service (error code: %d)\n", ret);
                    fprintf(stderr, "Note: This tool requires proper entitlements and root privileges.\n");
                    fprintf(stderr, "Try re-signing: ldid -Sentitlements.plist %s\n", argv[0]);
                    return 1;
                }
            } else {
                fprintf(stderr, "Error: Could not find IOMobileFramebuffer service\n");
                fprintf(stderr, "Note: This tool requires root privileges to access the framebuffer.\n");
                return 1;
            }
        }
        
        // Get the screen surface
        IOSurfaceRef screenSurface = NULL;
        ret = IOMobileFramebufferGetLayerDefaultSurface(framebufferConnection, 0, &screenSurface);
        
        // If the default surface is not available, try the displayed surface
        if (screenSurface == NULL) {
            ret = IOMobileFramebufferCopyLayerDisplayedSurface(framebufferConnection, 0, &screenSurface);
        }
        
        if (!screenSurface) {
            fprintf(stderr, "Error: Could not get screen surface (error code: %d)\n", ret);
            return 1;
        }
        
        // Save the screenshot
        bool success = saveScreenshotToPNG(screenSurface, outputFile);
        
        // Cleanup
        if (screenSurface) {
            CFRelease(screenSurface);
        }
        
        return success ? 0 : 1;
    }
}
