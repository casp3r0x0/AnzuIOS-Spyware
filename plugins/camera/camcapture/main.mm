#import <Foundation/Foundation.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <getopt.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define SOCKET_PATH "/tmp/camcapture.sock"

void printUsage(const char *programName) {
    printf("Usage: %s [OPTIONS]\n", programName);
    printf("\n");
    printf("Camera capture client for iOS 16+ rootless jailbreak\n");
    printf("Communicates with CamCaptureApp via Unix socket\n");
    printf("\n");
    printf("OPTIONS:\n");
    printf("  -c, --camera <front|back>  Camera to use (default: back)\n");
    printf("  -o, --output <path>        Output file path (default: /var/mobile/capture.jpg)\n");
    printf("  -q, --quality <1-100>      JPEG quality (default: 95)\n");
    printf("  -v, --verbose              Verbose output\n");
    printf("  -h, --help                 Show this help message\n");
    printf("\n");
    printf("EXAMPLES:\n");
    printf("  %s -c back -o /var/mobile/photo.jpg\n", programName);
    printf("  %s -c front -o /var/mobile/selfie.jpg -q 85\n", programName);
    printf("  %s --camera front --output /tmp/test.jpg --verbose\n", programName);
    printf("\n");
    printf("NOTES:\n");
    printf("  The CamCaptureApp must be running for this tool to work.\n");
    printf("  Launch it from your home screen before using this command.\n");
    printf("\n");
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        // Default values
        const char *cameraStr = "back";
        const char *outputPath = "/var/mobile/capture.jpg";
        int quality = 95;
        BOOL verbose = NO;
        
        // Parse command line arguments
        static struct option long_options[] = {
            {"camera",  required_argument, 0, 'c'},
            {"output",  required_argument, 0, 'o'},
            {"quality", required_argument, 0, 'q'},
            {"verbose", no_argument,       0, 'v'},
            {"help",    no_argument,       0, 'h'},
            {0, 0, 0, 0}
        };
        
        int opt;
        int option_index = 0;
        
        while ((opt = getopt_long(argc, argv, "c:o:q:vh", long_options, &option_index)) != -1) {
            switch (opt) {
                case 'c':
                    if (strcmp(optarg, "front") == 0 || strcmp(optarg, "back") == 0) {
                        cameraStr = optarg;
                    } else {
                        fprintf(stderr, "Error: Invalid camera position '%s'. Use 'front' or 'back'\n", optarg);
                        return 1;
                    }
                    break;
                    
                case 'o':
                    outputPath = optarg;
                    break;
                    
                case 'q':
                    quality = atoi(optarg);
                    if (quality < 1 || quality > 100) {
                        fprintf(stderr, "Error: Quality must be between 1 and 100\n");
                        return 1;
                    }
                    break;
                    
                case 'v':
                    verbose = YES;
                    break;
                    
                case 'h':
                    printUsage(argv[0]);
                    return 0;
                    
                default:
                    printUsage(argv[0]);
                    return 1;
            }
        }
        
        if (verbose) {
            printf("Camera Capture Client for iOS 16+\n");
            printf("Camera: %s\n", cameraStr);
            printf("Output: %s\n", outputPath);
            printf("Quality: %d%%\n", quality);
            printf("Connecting to daemon at %s...\n", SOCKET_PATH);
            printf("\n");
        }
        
        // Connect to daemon
        int sock = socket(AF_UNIX, SOCK_STREAM, 0);
        if (sock < 0) {
            fprintf(stderr, "Error: Failed to create socket\n");
            return 1;
        }
        
        struct sockaddr_un addr;
        memset(&addr, 0, sizeof(addr));
        addr.sun_family = AF_UNIX;
        strncpy(addr.sun_path, SOCKET_PATH, sizeof(addr.sun_path) - 1);
        
        if (connect(sock, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
            fprintf(stderr, "Error: Failed to connect to service. Is CamCaptureApp running?\n");
            fprintf(stderr, "Try: Launch the CamCapture app from your home screen\n");
            close(sock);
            return 1;
        }
        
        if (verbose) {
            printf("Connected to daemon\n");
        }
        
        // Build command string
        char command[1024];
        snprintf(command, sizeof(command), "camera:%s output:%s quality:%d", 
                cameraStr, outputPath, quality);
        
        if (verbose) {
            printf("Sending command: %s\n", command);
        }
        
        // Send command
        ssize_t written = write(sock, command, strlen(command));
        if (written < 0) {
            fprintf(stderr, "Error: Failed to send command to daemon\n");
            close(sock);
            return 1;
        }
        
        if (verbose) {
            printf("Waiting for response...\n");
        }
        
        // Receive response
        char response[1024] = {0};
        ssize_t bytesRead = read(sock, response, sizeof(response) - 1);
        close(sock);
        
        if (bytesRead < 0) {
            fprintf(stderr, "Error: Failed to read response from daemon\n");
            return 1;
        }
        
        if (strcmp(response, "OK") == 0) {
            if (verbose) {
                printf("Capture successful!\n");
            }
            printf("%s\n", outputPath);
            return 0;
        } else {
            fprintf(stderr, "Error: Capture failed\n");
            return 1;
        }
    }
}
