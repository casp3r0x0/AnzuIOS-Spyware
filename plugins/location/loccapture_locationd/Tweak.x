#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import <sys/socket.h>
#import <sys/un.h>
#import <sys/stat.h>
#import <unistd.h>
#import <objc/runtime.h>
#import <signal.h>

#define SOCKET_PATH "/tmp/loccapture.sock"
#define LOG_PATH "/tmp/loccapture_debug.txt"

// Forward declarations for libproc functions
#define PROC_ALL_PIDS 1
#define PROC_PIDPATHINFO_MAXSIZE 4096
extern int proc_listpids(uint32_t type, uint32_t typeinfo, void *buffer, int buffersize);
extern int proc_name(int pid, void *buffer, uint32_t buffersize);

static void logDebug(NSString *message) {
    NSString *timestamped = [NSString stringWithFormat:@"[%@] %@", [NSDate date], message];
    
    // Simple append using fopen
    FILE *file = fopen(LOG_PATH, "a");
    if (file) {
        fprintf(file, "%s", [timestamped UTF8String]);
        fclose(file);
    }
}

// Private CoreLocation interfaces used by locationd
@interface CLLocation (Private)
@property (nonatomic, readonly) CLLocationCoordinate2D coordinate;
@property (nonatomic, readonly) CLLocationDistance altitude;
@property (nonatomic, readonly) CLLocationAccuracy horizontalAccuracy;
@property (nonatomic, readonly) CLLocationAccuracy verticalAccuracy;
@property (nonatomic, readonly) CLLocationSpeed speed;
@property (nonatomic, readonly) CLLocationDirection course;
@property (nonatomic, readonly) NSDate *timestamp;
@end

// Private daemon interface
@interface CLDaemon : NSObject
+ (instancetype)sharedInstance;
- (CLLocation *)lastLocation;
- (void)performMigration;
@end

// Private location client
@interface CLLocationManager (Private)
- (id)initWithEffectiveBundleIdentifier:(NSString *)bundleId;
- (void)_setAllowsBackgroundLocationUpdates:(BOOL)allows;
@end

// Global variables for storing last location
static CLLocation *g_lastLocation = nil;
static NSLock *g_locationLock = nil;
static dispatch_semaphore_t g_locationSemaphore = nil;

// Hook into CLLocationManager's internal update method
%hook CLLocationManager

- (void)onClientEventLocation:(CLLocation *)location {
    %orig;
    
    logDebug([NSString stringWithFormat:@"[HOOK] onClientEventLocation called with location: %.6f, %.6f\n", 
             location.coordinate.latitude, location.coordinate.longitude]);
    
    // Store location
    [g_locationLock lock];
    g_lastLocation = location;
    [g_locationLock unlock];
    
    // Signal any waiting threads
    if (g_locationSemaphore) {
        dispatch_semaphore_signal(g_locationSemaphore);
    }
}

- (void)startUpdatingLocation {
    logDebug(@"[HOOK] CLLocationManager startUpdatingLocation called\n");
    %orig;
}

- (void)stopUpdatingLocation {
    logDebug(@"[HOOK] CLLocationManager stopUpdatingLocation called\n");
    %orig;
}

- (void)setDelegate:(id)delegate {
    logDebug([NSString stringWithFormat:@"[HOOK] CLLocationManager setDelegate: %@\n", delegate]);
    %orig;
}

- (CLLocation *)location {
    CLLocation *loc = %orig;
    if (loc) {
        logDebug([NSString stringWithFormat:@"[HOOK] CLLocationManager.location getter: %.6f, %.6f\n",
                 loc.coordinate.latitude, loc.coordinate.longitude]);
        
        // Store location
        [g_locationLock lock];
        if (!g_lastLocation || [loc.timestamp timeIntervalSinceDate:g_lastLocation.timestamp] > 0) {
            g_lastLocation = loc;
            
            // Signal if waiting
            if (g_locationSemaphore) {
                dispatch_semaphore_signal(g_locationSemaphore);
            }
        }
        [g_locationLock unlock];
    }
    return loc;
}

%end

// Hook CLDaemon - the main locationd daemon class
%hook CLDaemon

- (void)handleLocationUpdate:(CLLocation *)location {
    %orig;
    
    logDebug([NSString stringWithFormat:@"[HOOK] CLDaemon handleLocationUpdate: %.6f, %.6f\n",
             location.coordinate.latitude, location.coordinate.longitude]);
    
    // Store location
    [g_locationLock lock];
    g_lastLocation = location;
    [g_locationLock unlock];
    
    // Signal any waiting threads  
    if (g_locationSemaphore) {
        dispatch_semaphore_signal(g_locationSemaphore);
    }
}

- (void)sendLocation:(CLLocation *)location toClient:(id)client {
    logDebug([NSString stringWithFormat:@"[HOOK] CLDaemon sendLocation:toClient: %.6f, %.6f\n",
             location.coordinate.latitude, location.coordinate.longitude]);
    
    // Store location
    [g_locationLock lock];
    g_lastLocation = location;
    [g_locationLock unlock];
    
    // Signal any waiting threads
    if (g_locationSemaphore) {
        dispatch_semaphore_signal(g_locationSemaphore);
    }
    
    %orig;
}

- (void)onClientManagerStateTrackerNotification:(id)arg1 {
    logDebug(@"[HOOK] CLDaemon onClientManagerStateTrackerNotification\n");
    %orig;
}

%end

// Hook CLLocationInternalClient - handles client requests
%hook CLLocationInternalClient

- (void)setLocation:(CLLocation *)location {
    logDebug([NSString stringWithFormat:@"[HOOK] CLLocationInternalClient setLocation: %.6f, %.6f\n",
             location.coordinate.latitude, location.coordinate.longitude]);
    
    // Store location
    [g_locationLock lock];
    g_lastLocation = location;
    [g_locationLock unlock];
    
    // Signal any waiting threads
    if (g_locationSemaphore) {
        dispatch_semaphore_signal(g_locationSemaphore);
    }
    
    %orig;
}

%end

// Hook CLLocationManagerInternal - the actual implementation
%hook CLLocationManagerInternal

- (void)didUpdateLocations:(NSArray *)locations {
    logDebug([NSString stringWithFormat:@"[HOOK] CLLocationManagerInternal didUpdateLocations: %lu locations\n", (unsigned long)[locations count]]);
    
    if (locations.count > 0) {
        CLLocation *location = [locations lastObject];
        logDebug([NSString stringWithFormat:@"[HOOK] Location: %.6f, %.6f\n",
                 location.coordinate.latitude, location.coordinate.longitude]);
        
        // Store location
        [g_locationLock lock];
        g_lastLocation = location;
        [g_locationLock unlock];
        
        // Signal any waiting threads
        if (g_locationSemaphore) {
            dispatch_semaphore_signal(g_locationSemaphore);
        }
    }
    
    %orig;
}

%end

// Hook CLLocationProvider - GPS provider
%hook CLLocationProvider

- (void)locationProvider:(id)provider didUpdateLocation:(CLLocation *)location {
    logDebug([NSString stringWithFormat:@"[HOOK] CLLocationProvider didUpdateLocation: %.6f, %.6f\n",
             location.coordinate.latitude, location.coordinate.longitude]);
    
    // Store location
    [g_locationLock lock];
    g_lastLocation = location;
    [g_locationLock unlock];
    
    // Signal any waiting threads
    if (g_locationSemaphore) {
        dispatch_semaphore_signal(g_locationSemaphore);
    }
    
    %orig;
}

%end

// Helper function to trigger Maps app and kill it quickly
static void triggerMapsForLocation() {
    logDebug(@"Triggering Maps app to get GPS fix...\n");
    
    @try {
        Class LSApplicationWorkspace = objc_getClass("LSApplicationWorkspace");
        if (LSApplicationWorkspace) {
            id workspace = [LSApplicationWorkspace performSelector:@selector(defaultWorkspace)];
            
            if (workspace) {
                // Open Maps
                [workspace performSelector:@selector(openApplicationWithBundleID:) 
                                withObject:@"com.apple.Maps"];
                
                logDebug(@"Maps app opened, waiting for GPS fix...\n");
                
                // Wait for GPS to initialize and get location
                usleep(2500000); // 2.5 seconds
                
                // Kill Maps process
                pid_t pids[2048];
                int count = proc_listpids(PROC_ALL_PIDS, 0, pids, sizeof(pids));
                
                for (int i = 0; i < count / sizeof(pid_t); i++) {
                    pid_t pid = pids[i];
                    if (pid <= 0) continue;
                    
                    char name[PROC_PIDPATHINFO_MAXSIZE];
                    if (proc_name(pid, name, sizeof(name)) > 0) {
                        if (strcmp(name, "Maps") == 0) {
                            kill(pid, SIGKILL);
                            logDebug(@"Maps process killed\n");
                            break;
                        }
                    }
                }
            }
        }
    } @catch (NSException *e) {
        logDebug([NSString stringWithFormat:@"Exception triggering Maps: %@\n", e]);
    }
}

// Capture location by waiting for hooked updates or using cached location
static BOOL captureLocationDirect(NSString *outputPath, NSString *format, int timeout) {
    logDebug(@"captureLocationDirect called\n");
    
    // First, try to get location directly from CLDaemon
    logDebug(@"Trying to get location from CLDaemon...\n");
    
    CLLocation *daemonLoc = nil;
    @try {
        Class daemonClass = NSClassFromString(@"CLDaemon");
        if (daemonClass) {
            id daemon = [daemonClass performSelector:@selector(sharedInstance)];
            if (daemon && [daemon respondsToSelector:@selector(lastLocation)]) {
                daemonLoc = [daemon performSelector:@selector(lastLocation)];
                if (daemonLoc) {
                    logDebug([NSString stringWithFormat:@"Got location from CLDaemon: %.6f, %.6f\n",
                             daemonLoc.coordinate.latitude, daemonLoc.coordinate.longitude]);
                }
            }
        }
    } @catch (NSException *e) {
        logDebug([NSString stringWithFormat:@"Exception getting CLDaemon location: %@\n", e]);
    }
    
    if (daemonLoc && -[daemonLoc.timestamp timeIntervalSinceNow] < 300.0) {
        logDebug(@"Using CLDaemon location\n");
        [g_locationLock lock];
        g_lastLocation = daemonLoc;
        [g_locationLock unlock];
    } else {
        logDebug(@"No recent cached location, triggering Maps app...\n");
        
        // Launch Maps to trigger GPS
        triggerMapsForLocation();
        
        // Now try to get the location again from CLDaemon
        @try {
            Class daemonClass = NSClassFromString(@"CLDaemon");
            if (daemonClass) {
                id daemon = [daemonClass performSelector:@selector(sharedInstance)];
                if (daemon && [daemon respondsToSelector:@selector(lastLocation)]) {
                    daemonLoc = [daemon performSelector:@selector(lastLocation)];
                    if (daemonLoc) {
                        logDebug([NSString stringWithFormat:@"Got location after Maps trigger: %.6f, %.6f\n",
                                 daemonLoc.coordinate.latitude, daemonLoc.coordinate.longitude]);
                        
                        [g_locationLock lock];
                        g_lastLocation = daemonLoc;
                        [g_locationLock unlock];
                    }
                }
            }
        } @catch (NSException *e) {
            logDebug([NSString stringWithFormat:@"Exception getting location after Maps: %@\n", e]);
        }
        
        // If still no location, try CLLocationManager approach
        // If still no location, try CLLocationManager approach
        if (!g_lastLocation) {
            logDebug(@"Trying CLLocationManager with com.apple.Maps bundle ID...\n");
        
        // Try creating a CLLocationManager pretending to be Maps app
        __block CLLocation *cachedLoc = nil;
        dispatch_sync(dispatch_get_main_queue(), ^{
            @try {
                CLLocationManager *tempMgr = [[CLLocationManager alloc] initWithEffectiveBundleIdentifier:@"com.apple.Maps"];
                if (!tempMgr) {
                    tempMgr = [[CLLocationManager alloc] init];
                }
                
                tempMgr.desiredAccuracy = kCLLocationAccuracyBest;
                tempMgr.distanceFilter = kCLDistanceFilterNone;
                
                // Try to enable background updates
                if ([tempMgr respondsToSelector:@selector(_setAllowsBackgroundLocationUpdates:)]) {
                    [tempMgr performSelector:@selector(_setAllowsBackgroundLocationUpdates:) withObject:@YES];
                }
                
                cachedLoc = tempMgr.location;
                if (cachedLoc) {
                    logDebug([NSString stringWithFormat:@"Found cached location: %.6f, %.6f (age: %.1fs)\n",
                             cachedLoc.coordinate.latitude, cachedLoc.coordinate.longitude,
                             -[cachedLoc.timestamp timeIntervalSinceNow]]);
                } else {
                    logDebug(@"No cached location available, starting updates...\n");
                    [tempMgr startUpdatingLocation];
                    
                    // Wait a bit and check again
                    [NSThread sleepForTimeInterval:2.0];
                    cachedLoc = tempMgr.location;
                    
                    if (cachedLoc) {
                        logDebug([NSString stringWithFormat:@"Got location after startUpdatingLocation: %.6f, %.6f\n",
                                 cachedLoc.coordinate.latitude, cachedLoc.coordinate.longitude]);
                    }
                    
                    [tempMgr stopUpdatingLocation];
                }
            } @catch (NSException *e) {
                logDebug([NSString stringWithFormat:@"Exception: %@\n", e]);
            }
        });
        
        // If we have a recent cached location (< 5 minutes old), use it
        if (cachedLoc && -[cachedLoc.timestamp timeIntervalSinceNow] < 300.0) {
            logDebug(@"Using cached location\n");
            [g_locationLock lock];
            g_lastLocation = cachedLoc;
            [g_locationLock unlock];
        } else {
            // No recent cached location, need to wait for new location from hooks
            logDebug(@"Cached location too old or missing, waiting for live location...\n");
            
            // Create semaphore for waiting
            g_locationSemaphore = dispatch_semaphore_create(0);
            
            // Just wait for hooks to catch location from other apps
            logDebug([NSString stringWithFormat:@"Waiting up to %d seconds for location from any app...\n", timeout]);
            logDebug(@"Note: Open Maps or any location-using app to trigger location update\n");
            
            // Wait for location update from hooks
            dispatch_time_t timeoutTime = dispatch_time(DISPATCH_TIME_NOW, timeout * NSEC_PER_SEC);
            long result = dispatch_semaphore_wait(g_locationSemaphore, timeoutTime);
            
            g_locationSemaphore = nil;
            
            if (result != 0) {
                logDebug(@"Timeout waiting for location\n");
                return NO;
            }
        }
        }
    }
    
    [g_locationLock lock];
    CLLocation *location = g_lastLocation;
    [g_locationLock unlock];
    
    if (!location) {
        logDebug(@"No location captured\n");
        return NO;
    }
    
    logDebug([NSString stringWithFormat:@"Got location: %.6f, %.6f\n",
             location.coordinate.latitude, location.coordinate.longitude]);
    
    // Format and save location data
    NSString *locationData;
    if ([format isEqualToString:@"json"]) {
        NSDictionary *locationDict = @{
            @"latitude": @(location.coordinate.latitude),
            @"longitude": @(location.coordinate.longitude),
            @"altitude": @(location.altitude),
            @"accuracy": @(location.horizontalAccuracy),
            @"altitude_accuracy": @(location.verticalAccuracy),
            @"speed": @(location.speed),
            @"course": @(location.course),
            @"timestamp": [location.timestamp description]
        };
        
        NSError *error;
        NSData *jsonData = [NSJSONSerialization dataWithJSONObject:locationDict options:NSJSONWritingPrettyPrinted error:&error];
        if (error) {
            logDebug([NSString stringWithFormat:@"JSON error: %@\n", error]);
            return NO;
        }
        locationData = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
    } else {
        locationData = [NSString stringWithFormat:@"Latitude: %.6f\nLongitude: %.6f\nAltitude: %.2f m\nAccuracy: %.2f m\nSpeed: %.2f m/s\nCourse: %.2f°\nTimestamp: %@\n",
                       location.coordinate.latitude,
                       location.coordinate.longitude,
                       location.altitude,
                       location.horizontalAccuracy,
                       location.speed,
                       location.course,
                       location.timestamp];
    }
    
    // Save to file
    NSError *writeError;
    BOOL success = [locationData writeToFile:outputPath atomically:YES encoding:NSUTF8StringEncoding error:&writeError];
    
    if (success) {
        logDebug(@"Location saved successfully\n");
    } else {
        logDebug([NSString stringWithFormat:@"Failed to write file: %@\n", writeError]);
    }
    
    return success;
}

static int serverSocket = -1;

static void startSocketServer() {
    logDebug(@"startSocketServer called\n");
    
    unlink(SOCKET_PATH);
    
    serverSocket = socket(AF_UNIX, SOCK_STREAM, 0);
    if (serverSocket < 0) {
        logDebug(@"Failed to create socket\n");
        return;
    }
    
    logDebug(@"Socket created\n");
    
    struct sockaddr_un addr;
    memset(&addr, 0, sizeof(addr));
    addr.sun_family = AF_UNIX;
    strncpy(addr.sun_path, SOCKET_PATH, sizeof(addr.sun_path) - 1);
    
    if (bind(serverSocket, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        logDebug([NSString stringWithFormat:@"Bind failed: %s\n", strerror(errno)]);
        close(serverSocket);
        return;
    }
    
    logDebug(@"Socket bound\n");
    
    chmod(SOCKET_PATH, 0666);
    
    if (listen(serverSocket, 5) < 0) {
        logDebug(@"Listen failed\n");
        close(serverSocket);
        return;
    }
    
    logDebug(@"Socket listening!\n");
    NSLog(@"[LocCapture] Socket listening on %s", SOCKET_PATH);
    
    while (serverSocket >= 0) {
        int clientSocket = accept(serverSocket, NULL, NULL);
        if (clientSocket < 0) continue;
        
        logDebug(@"Client connected\n");
        
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            char buffer[1024] = {0};
            ssize_t bytesRead = read(clientSocket, buffer, sizeof(buffer) - 1);
            
            if (bytesRead <= 0) {
                close(clientSocket);
                return;
            }
            
            NSString *command = [NSString stringWithUTF8String:buffer];
            NSArray *parts = [command componentsSeparatedByString:@" "];
            
            NSString *outputPath = @"/var/mobile/location.json";
            NSString *format = @"json";
            NSString *accuracy = @"best";
            int timeout = 10;
            
            for (NSString *part in parts) {
                if ([part hasPrefix:@"output:"]) {
                    outputPath = [part substringFromIndex:7];
                } else if ([part hasPrefix:@"format:"]) {
                    format = [part substringFromIndex:7];
                } else if ([part hasPrefix:@"accuracy:"]) {
                    accuracy = [part substringFromIndex:9];
                } else if ([part hasPrefix:@"timeout:"]) {
                    timeout = [[part substringFromIndex:8] intValue];
                }
            }
            
            logDebug([NSString stringWithFormat:@"Processing: accuracy=%@, output=%@, format=%@, timeout=%d\n",
                           accuracy, outputPath, format, timeout]);
            
            BOOL success = captureLocationDirect(outputPath, format, timeout);
            
            char response[4096];
            if (success) {
                snprintf(response, sizeof(response), "OK:Location captured successfully");
            } else {
                snprintf(response, sizeof(response), "ERROR:Failed to capture location");
            }
            
            write(clientSocket, response, strlen(response));
            close(clientSocket);
        });
    }
}

%ctor {
    @autoreleasepool {
        // Initialize global lock
        g_locationLock = [[NSLock alloc] init];
        
        [@"LocCapture tweak loaded!\n" writeToFile:@"/var/mobile/loccapture_loaded.txt" atomically:YES encoding:NSUTF8StringEncoding error:nil];
        
        NSString *processName = [[NSProcessInfo processInfo] processName];
        NSLog(@"[LocCapture] Loaded into: %@", processName);
        
        logDebug([NSString stringWithFormat:@"Process: %@\n", processName]);
        
        if ([processName isEqualToString:@"locationd"]) {
            logDebug(@"Starting socket server in locationd...\n");
            
            dispatch_queue_t socketQueue = dispatch_queue_create("com.loccapture.socket", DISPATCH_QUEUE_SERIAL);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), socketQueue, ^{
                logDebug(@"Socket thread started\n");
                startSocketServer();
            });
        }
    }
}

