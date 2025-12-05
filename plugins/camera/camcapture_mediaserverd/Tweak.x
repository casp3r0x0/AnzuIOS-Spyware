#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <sys/socket.h>
#import <sys/un.h>
#import <sys/stat.h>
#import <unistd.h>
#import <AudioToolbox/AudioToolbox.h>
#import <objc/runtime.h>

#define SOCKET_PATH "/tmp/camcapture.sock"

static BOOL suppressShutterSound = NO;
static BOOL hideIndicator = NO;

/****************** UIStatusBarSensorActivity *********************/
/** for home button devices (iOS 14-16) **/

@interface _UIStatusBarSensorActivityView : UIView
-(void)setSensorActivityView:(id)view;
@end

@interface _UIStatusBarSensorActivityItem : UIView
@end

%hook _UIStatusBarSensorActivityView
-(void)setSensorActivityView:(id)view {
	%orig(NULL);
}
-(void)layoutSubviews {
	[self setHidden:YES];
}
%end

%hook _UIStatusBarSensorActivityItem
-(void)layoutSubviews {
	[self setHidden:YES];
}
%end

/******************** SBRecordingIndicator **********************/
/** for non-home button devices (notch/dynamic island) **/

@interface SBRecordingIndicatorViewController : UIViewController 
@property (assign,nonatomic) BOOL isStatusBarPortal;
@property (getter=indicatorView,nonatomic,readonly) UIView * indicatorView;
-(UIView *)indicatorView;
-(void)_updateIndicatorLayerSize:(double)arg1 opacity:(double)arg2;
-(void)_updateIndicatorViewSize:(double)arg1 alpha:(double)arg2;
-(void)animateIndicatorVisible:(BOOL)arg1;
-(BOOL)isStatusBarPortal;
@end

%hook SBRecordingIndicatorViewController
-(id)indicatorView {
	return NULL;
}
-(void)_updateIndicatorLayerSize:(double)arg1 opacity:(double)arg2 {
	%orig(arg1, 0.0);
}
-(void)_updateIndicatorViewSize:(double)arg1 alpha:(double)arg2 {
	%orig(arg1, 0.0);
}
-(BOOL)isStatusBarPortal {
	return NO;
}
-(void)animateIndicatorVisible:(BOOL)arg1{
	%orig(NO);
}
%end

// Hook AudioServicesPlaySystemSound to suppress shutter sound
%hookf(void, AudioServicesPlaySystemSound, SystemSoundID inSystemSoundID) {
    if (suppressShutterSound && inSystemSoundID == 1108) {
        return;
    }
    %orig;
}

@interface CameraCapture : NSObject <AVCapturePhotoCaptureDelegate>
@property (nonatomic, strong) AVCaptureSession *session;
@property (nonatomic, strong) AVCapturePhotoOutput *output;
@property (nonatomic, strong) NSString *outputPath;
@property (nonatomic, assign) int quality;
@property (nonatomic, strong) dispatch_semaphore_t semaphore;
@property (nonatomic, assign) BOOL success;
- (BOOL)captureWithCamera:(NSInteger)position output:(NSString *)path quality:(int)q;
@end

@implementation CameraCapture

- (BOOL)captureWithCamera:(NSInteger)position output:(NSString *)path quality:(int)q {
    [@"captureWithCamera called\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
    
    self.outputPath = path;
    self.quality = q;
    self.success = NO;
    
    suppressShutterSound = YES;
    hideIndicator = YES;
    
    self.session = [[AVCaptureSession alloc] init];
    self.session.sessionPreset = AVCaptureSessionPresetPhoto;
    
    AVCaptureDevicePosition devicePosition = (position == 1) ? 
        AVCaptureDevicePositionFront : AVCaptureDevicePositionBack;
    
    AVCaptureDeviceDiscoverySession *discoverySession = [AVCaptureDeviceDiscoverySession 
        discoverySessionWithDeviceTypes:@[AVCaptureDeviceTypeBuiltInWideAngleCamera]
                              mediaType:AVMediaTypeVideo
                               position:devicePosition];
    
    AVCaptureDevice *device = discoverySession.devices.firstObject;
    if (!device) {
        [@"No camera device found\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
        return NO;
    }
    
    [@"Camera device found\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
    
    NSError *error = nil;
    AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:device error:&error];
    if (error || ![self.session canAddInput:input]) {
        NSString *err = [NSString stringWithFormat:@"Input error: %@\n", error];
        [err writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
        return NO;
    }
    
    [self.session addInput:input];
    
    self.output = [[AVCapturePhotoOutput alloc] init];
    if (![self.session canAddOutput:self.output]) {
        [@"Cannot add output\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
        return NO;
    }
    
    [self.session addOutput:self.output];
    [@"Session configured, starting...\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
    
    [self.session startRunning];
    
    [NSThread sleepForTimeInterval:0.5];
    
    [@"Capturing photo...\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
    
    self.semaphore = dispatch_semaphore_create(0);
    
    AVCapturePhotoSettings *settings = [AVCapturePhotoSettings photoSettings];
    
    // Must call capturePhoto on main thread
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.output capturePhotoWithSettings:settings delegate:self];
    });
    
    dispatch_semaphore_wait(self.semaphore, dispatch_time(DISPATCH_TIME_NOW, 15 * NSEC_PER_SEC));
    
    [@"Waiting done\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
    
    [self.session stopRunning];
    
    suppressShutterSound = NO;
    hideIndicator = NO;
    
    return self.success;
}

- (void)captureOutput:(AVCapturePhotoOutput *)output 
didFinishProcessingPhoto:(AVCapturePhoto *)photo 
                error:(NSError *)error {
    [@"Delegate called\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
    
    if (error) {
        NSString *err = [NSString stringWithFormat:@"Photo error: %@\n", error];
        [err writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
        dispatch_semaphore_signal(self.semaphore);
        return;
    }
    
    NSData *imageData = [photo fileDataRepresentation];
    if (!imageData) {
        [@"No image data\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
        dispatch_semaphore_signal(self.semaphore);
        return;
    }
    
    [@"Got image data\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
    
    UIImage *image = [UIImage imageWithData:imageData];
    NSData *jpegData = UIImageJPEGRepresentation(image, self.quality / 100.0);
    
    if (!jpegData) {
        [@"Failed to create JPEG\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
        dispatch_semaphore_signal(self.semaphore);
        return;
    }
    
    [@"Writing to file...\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
    
    self.success = [jpegData writeToFile:self.outputPath atomically:YES];
    
    NSString *result = [NSString stringWithFormat:@"Write result: %d\n", self.success];
    [result writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
    
    dispatch_semaphore_signal(self.semaphore);
}

@end

static int serverSocket = -1;
static dispatch_queue_t socketQueue;

static void startSocketServer() {
    [@"startSocketServer called\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
    
    unlink(SOCKET_PATH);
    
    serverSocket = socket(AF_UNIX, SOCK_STREAM, 0);
    if (serverSocket < 0) {
        [@"Failed to create socket\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
        return;
    }
    
    [@"Socket created\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
    
    struct sockaddr_un addr;
    memset(&addr, 0, sizeof(addr));
    addr.sun_family = AF_UNIX;
    strncpy(addr.sun_path, SOCKET_PATH, sizeof(addr.sun_path) - 1);
    
    if (bind(serverSocket, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        NSString *err = [NSString stringWithFormat:@"Bind failed: %s\n", strerror(errno)];
        [err writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
        close(serverSocket);
        return;
    }
    
    [@"Socket bound\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
    
    chmod(SOCKET_PATH, 0666);
    
    if (listen(serverSocket, 5) < 0) {
        [@"Listen failed\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
        close(serverSocket);
        return;
    }
    
    [@"Socket listening!\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
    NSLog(@"[CamCapture] Socket listening on %s", SOCKET_PATH);
    
    while (serverSocket >= 0) {
        int clientSocket = accept(serverSocket, NULL, NULL);
        if (clientSocket < 0) continue;
        
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            char buffer[1024] = {0};
            read(clientSocket, buffer, sizeof(buffer) - 1);
            
            NSString *command = [NSString stringWithUTF8String:buffer];
            NSArray *parts = [command componentsSeparatedByString:@" "];
            
            NSInteger camera = 0;
            NSString *outputPath = @"/var/mobile/capture.jpg";
            int quality = 95;
            
            for (NSString *part in parts) {
                if ([part hasPrefix:@"camera:"]) {
                    camera = [[part substringFromIndex:7] isEqualToString:@"front"] ? 1 : 0;
                } else if ([part hasPrefix:@"output:"]) {
                    outputPath = [part substringFromIndex:7];
                } else if ([part hasPrefix:@"quality:"]) {
                    quality = [[part substringFromIndex:8] intValue];
                }
            }
            
            CameraCapture *capture = [[CameraCapture alloc] init];
            BOOL success = [capture captureWithCamera:camera output:outputPath quality:quality];
            
            const char *response = success ? "OK" : "ERROR";
            write(clientSocket, response, strlen(response));
            close(clientSocket);
        });
    }
}

%ctor {
    @autoreleasepool {
        // Write a debug file to confirm tweak loads
        [@"Tweak loaded!" writeToFile:@"/var/mobile/camcapture_loaded.txt" atomically:YES encoding:NSUTF8StringEncoding error:nil];
        
        NSString *processName = [[NSProcessInfo processInfo] processName];
        NSLog(@"[CamCapture] Loaded into: %@", processName);
        
        NSString *log = [NSString stringWithFormat:@"Process: %@\n", processName];
        [log writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:YES encoding:NSUTF8StringEncoding error:nil];
        
        if ([processName isEqualToString:@"mediaserverd"] || [processName isEqualToString:@"SpringBoard"]) {
            [@"Starting socket server...\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
            
            socketQueue = dispatch_queue_create("com.camcapture.socket", DISPATCH_QUEUE_SERIAL);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), socketQueue, ^{
                [@"Socket thread started\n" writeToFile:@"/var/mobile/camcapture_debug.txt" atomically:NO encoding:NSUTF8StringEncoding error:nil];
                startSocketServer();
            });
        }
    }
}
