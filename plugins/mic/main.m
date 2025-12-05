#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>

@interface MicRecorder : NSObject <AVAudioRecorderDelegate>
@property (nonatomic, strong) AVAudioRecorder *audioRecorder;
@property (nonatomic) BOOL isRecording;
@property (nonatomic) BOOL recordingFinished;
@end

@implementation MicRecorder

- (BOOL)startRecordingForDuration:(NSInteger)seconds outputPath:(NSString *)outputPath {
    // Set up audio session
    NSError *error = nil;
    AVAudioSession *audioSession = [AVAudioSession sharedInstance];
    
    // Try to override the port to use the built-in microphone
    [audioSession setCategory:AVAudioSessionCategoryRecord 
                         mode:AVAudioSessionModeMeasurement
                      options:0
                        error:&error];
    if (error) {
        error = nil;
    }
    
    // Set preferred input to built-in mic if available
    NSArray *availableInputs = [audioSession availableInputs];
    for (AVAudioSessionPortDescription *port in availableInputs) {
        if ([port.portType isEqualToString:AVAudioSessionPortBuiltInMic]) {
            [audioSession setPreferredInput:port error:&error];
            if (error) {
                error = nil;
            }
            break;
        }
    }
    
    [audioSession setActive:YES error:&error];
    if (error) {
        return NO;
    }
    
    // Check if input is available
    if (![audioSession isInputAvailable]) {
        return NO;
    }
    
    // Set up recording settings - use simpler settings
    NSDictionary *recordSettings = @{
        AVFormatIDKey: @(kAudioFormatLinearPCM),
        AVSampleRateKey: @16000.0,
        AVNumberOfChannelsKey: @1,
        AVLinearPCMBitDepthKey: @16,
        AVLinearPCMIsBigEndianKey: @NO,
        AVLinearPCMIsFloatKey: @NO
    };
    
    // Create output URL
    NSURL *outputURL = [NSURL fileURLWithPath:outputPath];
    
    // Delete existing file if present
    [[NSFileManager defaultManager] removeItemAtURL:outputURL error:nil];
    
    // Initialize recorder
    self.audioRecorder = [[AVAudioRecorder alloc] initWithURL:outputURL
                                                      settings:recordSettings
                                                         error:&error];
    if (error) {
        return NO;
    }
    
    self.audioRecorder.delegate = self;
    self.audioRecorder.meteringEnabled = YES;
    
    // Prepare to record
    if (![self.audioRecorder prepareToRecord]) {
        return NO;
    }
    
    // Start recording
    BOOL success = [self.audioRecorder record];
    if (!success) {
        return NO;
    }
    
    self.isRecording = YES;
    self.recordingFinished = NO;
    
    // Monitor recording levels periodically
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        for (int i = 0; i < seconds; i++) {
            sleep(1);
            if (!self.audioRecorder.isRecording) {
                break;
            }
        }
    });
    
    // Schedule stop after duration
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self stopRecording];
    });
    
    return YES;
}

- (void)stopRecording {
    if (self.audioRecorder && self.isRecording) {
        [self.audioRecorder stop];
        self.isRecording = NO;
        
        // Deactivate audio session
        NSError *error = nil;
        [[AVAudioSession sharedInstance] setActive:NO error:&error];
    }
}

#pragma mark - AVAudioRecorderDelegate

- (void)audioRecorderDidFinishRecording:(AVAudioRecorder *)recorder successfully:(BOOL)flag {
    self.recordingFinished = YES;
    if (flag) {
        NSError *error = nil;
        NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:recorder.url.path error:&error];
        unsigned long long fileSize = [attrs fileSize];
        printf("Recording saved to: %s\n", [recorder.url.path UTF8String]);
        printf("File size: %llu bytes\n", fileSize);
    }
}

- (void)audioRecorderEncodeErrorDidOccur:(AVAudioRecorder *)recorder error:(NSError *)error {
    self.recordingFinished = YES;
}

@end

void printUsage(const char *programName) {
    printf("Usage: %s <seconds> [output_file]\n", programName);
    printf("  seconds      - Duration to record in seconds (1-3600)\n");
    printf("  output_file  - Optional output file path (default: /var/mobile/recording.wav)\n");
    printf("\nExample:\n");
    printf("  %s 10                          # Record for 10 seconds\n", programName);
    printf("  %s 30 /var/mobile/voice.wav   # Record for 30 seconds to custom path\n", programName);
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        // Check arguments
        if (argc < 2) {
            printUsage(argv[0]);
            return 1;
        }
        
        // Parse duration
        NSInteger seconds = atoi(argv[1]);
        if (seconds < 1 || seconds > 3600) {
            fprintf(stderr, "Error: Duration must be between 1 and 3600 seconds\n");
            printUsage(argv[0]);
            return 1;
        }
        
        // Parse output path
        NSString *outputPath;
        if (argc >= 3) {
            outputPath = [NSString stringWithUTF8String:argv[2]];
        } else {
            outputPath = @"/var/mobile/recording.wav";
        }
        
        // Check if output directory exists
        NSString *outputDir = [outputPath stringByDeletingLastPathComponent];
        NSFileManager *fileManager = [NSFileManager defaultManager];
        BOOL isDir = NO;
        if (![fileManager fileExistsAtPath:outputDir isDirectory:&isDir] || !isDir) {
            fprintf(stderr, "Error: Output directory does not exist: %s\n", [outputDir UTF8String]);
            return 1;
        }
        
        // Create recorder and start recording
        MicRecorder *recorder = [[MicRecorder alloc] init];
        
        if (![recorder startRecordingForDuration:seconds outputPath:outputPath]) {
            fprintf(stderr, "Error: Failed to start recording\n");
            return 1;
        }
        
        // Keep the run loop alive for the recording duration + 1 second buffer
        NSRunLoop *runLoop = [NSRunLoop currentRunLoop];
        NSDate *endDate = [NSDate dateWithTimeIntervalSinceNow:seconds + 1.0];
        
        while (!recorder.recordingFinished && [endDate timeIntervalSinceNow] > 0) {
            [runLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        }
        
        // Give a moment for cleanup
        [NSThread sleepForTimeInterval:0.5];
        
        return 0;
    }
}
