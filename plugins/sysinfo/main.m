#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <sys/utsname.h>
#import <sys/sysctl.h>
#import <mach/mach.h>
#import <sys/mount.h>
#import <CoreTelephony/CTTelephonyNetworkInfo.h>
#import <CoreTelephony/CTCarrier.h>

// MobileGestalt functions
extern CFPropertyListRef MGCopyAnswer(CFStringRef property);

@interface SystemInfo : NSObject
+ (NSDictionary *)getDeviceInfo;
+ (NSDictionary *)getHardwareInfo;
+ (NSDictionary *)getStorageInfo;
+ (NSDictionary *)getMemoryInfo;
+ (NSDictionary *)getNetworkInfo;
+ (NSDictionary *)getJailbreakInfo;
+ (NSDictionary *)getBatteryInfo;
@end

@implementation SystemInfo

+ (NSString *)getMobileGestaltValue:(NSString *)key {
    CFStringRef cfKey = (__bridge CFStringRef)key;
    CFPropertyListRef value = MGCopyAnswer(cfKey);
    if (value) {
        NSString *result = [NSString stringWithFormat:@"%@", (__bridge id)value];
        CFRelease(value);
        return result;
    }
    return @"N/A";
}

+ (NSDictionary *)getDeviceInfo {
    UIDevice *device = [UIDevice currentDevice];
    
    return @{
        @"device_name": device.name ?: @"N/A",
        @"device_model": device.model ?: @"N/A",
        @"system_name": device.systemName ?: @"N/A",
        @"system_version": device.systemVersion ?: @"N/A",
        @"product_type": [self getMobileGestaltValue:@"ProductType"],
        @"build_version": [self getMobileGestaltValue:@"BuildVersion"],
        @"serial_number": [self getMobileGestaltValue:@"SerialNumber"],
        @"udid": [self getMobileGestaltValue:@"UniqueDeviceID"],
        @"region_code": [self getMobileGestaltValue:@"RegionCode"]
    };
}

+ (NSDictionary *)getHardwareInfo {
    struct utsname systemInfo;
    uname(&systemInfo);
    
    size_t size;
    int mib[2];
    
    // CPU Count
    mib[0] = CTL_HW;
    mib[1] = HW_NCPU;
    int ncpu;
    size = sizeof(ncpu);
    sysctl(mib, 2, &ncpu, &size, NULL, 0);
    
    // CPU Frequency
    uint64_t cpuFreq = 0;
    size = sizeof(cpuFreq);
    sysctlbyname("hw.cpufrequency", &cpuFreq, &size, NULL, 0);
    
    // Screen Resolution
    CGRect screenBounds = [[UIScreen mainScreen] bounds];
    CGFloat scale = [[UIScreen mainScreen] scale];
    
    NSMutableDictionary *hardware = [@{
        @"machine": [NSString stringWithUTF8String:systemInfo.machine] ?: @"N/A",
        @"cpu_architecture": [self getMobileGestaltValue:@"CPUArchitecture"],
        @"cpu_cores": @(ncpu),
        @"chip_id": [self getMobileGestaltValue:@"ChipID"],
        @"board_id": [self getMobileGestaltValue:@"BoardId"],
        @"screen_resolution": @{
            @"width": @(screenBounds.size.width * scale),
            @"height": @(screenBounds.size.height * scale),
            @"scale": @(scale)
        }
    } mutableCopy];
    
    if (cpuFreq > 0) {
        hardware[@"cpu_frequency_ghz"] = @(cpuFreq / 1000000000.0);
    }
    
    return hardware;
}

+ (NSDictionary *)getStorageInfo {
    NSError *error = nil;
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSDictionary *dictionary = [[NSFileManager defaultManager] attributesOfFileSystemForPath:[paths lastObject] error:&error];
    
    if (dictionary) {
        NSNumber *fileSystemSize = [dictionary objectForKey:NSFileSystemSize];
        NSNumber *freeSize = [dictionary objectForKey:NSFileSystemFreeSize];
        
        unsigned long long totalSpace = [fileSystemSize unsignedLongLongValue];
        unsigned long long freeSpace = [freeSize unsignedLongLongValue];
        unsigned long long usedSpace = totalSpace - freeSpace;
        
        return @{
            @"total_gb": @(totalSpace / (1024.0 * 1024.0 * 1024.0)),
            @"used_gb": @(usedSpace / (1024.0 * 1024.0 * 1024.0)),
            @"free_gb": @(freeSpace / (1024.0 * 1024.0 * 1024.0)),
            @"usage_percentage": @((usedSpace / (double)totalSpace) * 100.0)
        };
    }
    
    return @{};
}

+ (NSDictionary *)getMemoryInfo {
    // Total Physical Memory
    size_t size;
    int mib[2];
    mib[0] = CTL_HW;
    mib[1] = HW_MEMSIZE;
    uint64_t memsize;
    size = sizeof(memsize);
    sysctl(mib, 2, &memsize, &size, NULL, 0);
    
    NSMutableDictionary *memory = [@{
        @"total_ram_gb": @(memsize / (1024.0 * 1024.0 * 1024.0))
    } mutableCopy];
    
    // Available Memory
    mach_port_t host_port = mach_host_self();
    mach_msg_type_number_t host_size = sizeof(vm_statistics_data_t) / sizeof(integer_t);
    vm_size_t pagesize;
    vm_statistics_data_t vm_stat;
    
    host_page_size(host_port, &pagesize);
    
    if (host_statistics(host_port, HOST_VM_INFO, (host_info_t)&vm_stat, &host_size) == KERN_SUCCESS) {
        unsigned long long free_memory = (unsigned long long)vm_stat.free_count * (unsigned long long)pagesize;
        unsigned long long used_memory = memsize - free_memory;
        
        memory[@"used_ram_gb"] = @(used_memory / (1024.0 * 1024.0 * 1024.0));
        memory[@"free_ram_gb"] = @(free_memory / (1024.0 * 1024.0 * 1024.0));
        memory[@"active_pages"] = @(vm_stat.active_count);
        memory[@"inactive_pages"] = @(vm_stat.inactive_count);
        memory[@"wired_pages"] = @(vm_stat.wire_count);
        memory[@"page_size_bytes"] = @((unsigned int)pagesize);
    }
    
    return memory;
}

+ (NSDictionary *)getNetworkInfo {
    NSMutableDictionary *network = [NSMutableDictionary dictionary];
    CTTelephonyNetworkInfo *networkInfo = [[CTTelephonyNetworkInfo alloc] init];
    
    // Use new API for iOS 12+, fallback to old API for compatibility
    if (@available(iOS 12.0, *)) {
        NSDictionary *carriers = [networkInfo serviceSubscriberCellularProviders];
        if (carriers && carriers.count > 0) {
            CTCarrier *carrier = [carriers.allValues firstObject];
            if (carrier) {
                network[@"carrier_name"] = carrier.carrierName ?: @"N/A";
                network[@"mobile_country_code"] = carrier.mobileCountryCode ?: @"N/A";
                network[@"mobile_network_code"] = carrier.mobileNetworkCode ?: @"N/A";
                network[@"iso_country_code"] = carrier.isoCountryCode ?: @"N/A";
            }
        }
        
        NSDictionary *radioTechs = [networkInfo serviceCurrentRadioAccessTechnology];
        if (radioTechs && radioTechs.count > 0) {
            NSString *currentRadio = [radioTechs.allValues firstObject];
            if (currentRadio) {
                network[@"radio_technology"] = currentRadio;
            }
        }
    } else {
        // Fallback for iOS < 12
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        CTCarrier *carrier = [networkInfo subscriberCellularProvider];
        if (carrier) {
            network[@"carrier_name"] = carrier.carrierName ?: @"N/A";
            network[@"mobile_country_code"] = carrier.mobileCountryCode ?: @"N/A";
            network[@"mobile_network_code"] = carrier.mobileNetworkCode ?: @"N/A";
            network[@"iso_country_code"] = carrier.isoCountryCode ?: @"N/A";
        }
        
        NSString *currentRadio = networkInfo.currentRadioAccessTechnology;
        if (currentRadio) {
            network[@"radio_technology"] = currentRadio;
        }
#pragma clang diagnostic pop
    }
    
    network[@"wifi_mac_address"] = [self getMobileGestaltValue:@"WifiAddress"];
    network[@"bluetooth_address"] = [self getMobileGestaltValue:@"BluetoothAddress"];
    
    return network;
}

+ (NSDictionary *)getJailbreakInfo {
    NSMutableDictionary *jailbreak = [NSMutableDictionary dictionary];
    NSFileManager *fm = [NSFileManager defaultManager];
    
    NSArray *jbPaths = @[
        @"/var/jb",
        @"/var/jb/usr/bin",
        @"/var/jb/usr/sbin", 
        @"/var/jb/Library",
        @"/.procursus_strapped",
        @"/var/jb/.procursus_strapped"
    ];
    
    BOOL isRootless = NO;
    for (NSString *path in jbPaths) {
        if ([fm fileExistsAtPath:path]) {
            isRootless = YES;
            break;
        }
    }
    
    jailbreak[@"rootless_jailbreak"] = @(isRootless);
    
    if (isRootless) {
        jailbreak[@"jailbreak_root"] = @"/var/jb";
    }
    
    // Check for common jailbreak tools
    NSArray *jbTools = @[
        @"/var/jb/usr/bin/apt",
        @"/var/jb/usr/bin/dpkg",
        @"/var/jb/usr/bin/cydia",
        @"/var/jb/Applications/Sileo.app",
        @"/var/jb/Applications/Zebra.app"
    ];
    
    NSMutableArray *installedTools = [NSMutableArray array];
    for (NSString *tool in jbTools) {
        if ([fm fileExistsAtPath:tool]) {
            [installedTools addObject:[tool lastPathComponent]];
        }
    }
    
    jailbreak[@"installed_tools"] = installedTools;
    
    // Check kernel version
    struct utsname systemInfo;
    uname(&systemInfo);
    jailbreak[@"kernel_version"] = [NSString stringWithUTF8String:systemInfo.release] ?: @"N/A";
    
    return jailbreak;
}

+ (NSDictionary *)getBatteryInfo {
    UIDevice *device = [UIDevice currentDevice];
    device.batteryMonitoringEnabled = YES;
    
    float batteryLevel = device.batteryLevel;
    UIDeviceBatteryState batteryState = device.batteryState;
    
    NSMutableDictionary *battery = [NSMutableDictionary dictionary];
    
    if (batteryLevel >= 0) {
        battery[@"battery_level_percentage"] = @(batteryLevel * 100);
    } else {
        battery[@"battery_level_percentage"] = @"Unknown";
    }
    
    NSString *stateString;
    switch (batteryState) {
        case UIDeviceBatteryStateUnknown:
            stateString = @"Unknown";
            break;
        case UIDeviceBatteryStateUnplugged:
            stateString = @"Unplugged";
            break;
        case UIDeviceBatteryStateCharging:
            stateString = @"Charging";
            break;
        case UIDeviceBatteryStateFull:
            stateString = @"Full";
            break;
    }
    
    battery[@"battery_state"] = stateString;
    
    NSString *batteryHealth = [self getMobileGestaltValue:@"BatteryCurrentCapacity"];
    if (![batteryHealth isEqualToString:@"N/A"]) {
        battery[@"battery_health"] = batteryHealth;
    }
    
    return battery;
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        NSMutableDictionary *systemInfo = [NSMutableDictionary dictionary];
        
        systemInfo[@"device"] = [SystemInfo getDeviceInfo];
        systemInfo[@"hardware"] = [SystemInfo getHardwareInfo];
        systemInfo[@"storage"] = [SystemInfo getStorageInfo];
        systemInfo[@"memory"] = [SystemInfo getMemoryInfo];
        systemInfo[@"network"] = [SystemInfo getNetworkInfo];
        systemInfo[@"jailbreak"] = [SystemInfo getJailbreakInfo];
        systemInfo[@"battery"] = [SystemInfo getBatteryInfo];
        
        // Convert to JSON
        NSError *error = nil;
        NSData *jsonData = [NSJSONSerialization dataWithJSONObject:systemInfo
                                                           options:NSJSONWritingPrettyPrinted
                                                             error:&error];
        
        if (jsonData && !error) {
            NSString *jsonString = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
            printf("%s\n", [jsonString UTF8String]);
        } else {
            fprintf(stderr, "Error generating JSON: %s\n", [[error localizedDescription] UTF8String]);
            return 1;
        }
    }
    return 0;
}
