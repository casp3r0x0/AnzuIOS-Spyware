#import <Foundation/Foundation.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <getopt.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define SOCKET_PATH "/tmp/loccapture.sock"

void printUsage(const char *programName) {
    printf("Usage: %s [OPTIONS]\n", programName);
    printf("\n");
    printf("Location capture client for iOS 16+ rootless jailbreak\n");
    printf("Communicates with locationd via Unix socket\n");
    printf("\n");
    printf("OPTIONS:\n");
    printf("  -o, --output <path>        Output file path (default: /var/mobile/location.json)\n");
    printf("  -f, --format <json|text>   Output format (default: json)\n");
    printf("  -a, --accuracy <best|high|low>  Accuracy level (default: best)\n");
    printf("  -t, --timeout <seconds>    Timeout for location fix (default: 10)\n");
    printf("  -v, --verbose              Verbose output\n");
    printf("  -h, --help                 Show this help message\n");
    printf("\n");
    printf("EXAMPLES:\n");
    printf("  %s -o /var/mobile/location.json\n", programName);
    printf("  %s -f text -o /tmp/coords.txt\n", programName);
    printf("  %s --accuracy high --timeout 15 --verbose\n", programName);
    printf("\n");
    printf("NOTES:\n");
    printf("  The locationd daemon tweak must be installed and active.\n");
    printf("  Requires location services to be enabled.\n");
    printf("\n");
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        // Default values
        const char *outputPath = "/var/mobile/location.json";
        const char *format = "json";
        const char *accuracy = "best";
        int timeout = 10;
        BOOL verbose = NO;
        
        // Parse command line arguments
        static struct option long_options[] = {
            {"output",   required_argument, 0, 'o'},
            {"format",   required_argument, 0, 'f'},
            {"accuracy", required_argument, 0, 'a'},
            {"timeout",  required_argument, 0, 't'},
            {"verbose",  no_argument,       0, 'v'},
            {"help",     no_argument,       0, 'h'},
            {0, 0, 0, 0}
        };
        
        int opt;
        int option_index = 0;
        
        while ((opt = getopt_long(argc, argv, "o:f:a:t:vh", long_options, &option_index)) != -1) {
            switch (opt) {
                case 'o':
                    outputPath = optarg;
                    break;
                    
                case 'f':
                    if (strcmp(optarg, "json") == 0 || strcmp(optarg, "text") == 0) {
                        format = optarg;
                    } else {
                        fprintf(stderr, "Error: Invalid format '%s'. Use 'json' or 'text'\n", optarg);
                        return 1;
                    }
                    break;
                    
                case 'a':
                    if (strcmp(optarg, "best") == 0 || strcmp(optarg, "high") == 0 || strcmp(optarg, "low") == 0) {
                        accuracy = optarg;
                    } else {
                        fprintf(stderr, "Error: Invalid accuracy '%s'. Use 'best', 'high', or 'low'\n", optarg);
                        return 1;
                    }
                    break;
                    
                case 't':
                    timeout = atoi(optarg);
                    if (timeout < 1 || timeout > 60) {
                        fprintf(stderr, "Error: Timeout must be between 1 and 60 seconds\n");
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
            printf("Location Capture Client for iOS 16+\n");
            printf("Output: %s\n", outputPath);
            printf("Format: %s\n", format);
            printf("Accuracy: %s\n", accuracy);
            printf("Timeout: %d seconds\n", timeout);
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
            fprintf(stderr, "Error: Failed to connect to location service.\n");
            fprintf(stderr, "Make sure the locationd tweak is installed and active.\n");
            close(sock);
            return 1;
        }
        
        if (verbose) {
            printf("Connected to daemon\n");
        }
        
        // Build command string
        char command[1024];
        snprintf(command, sizeof(command), "output:%s format:%s accuracy:%s timeout:%d", 
                outputPath, format, accuracy, timeout);
        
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
            printf("Waiting for location fix...\n");
        }
        
        // Receive response (with extended timeout)
        char response[4096] = {0};
        ssize_t bytesRead = read(sock, response, sizeof(response) - 1);
        close(sock);
        
        if (bytesRead < 0) {
            fprintf(stderr, "Error: Failed to read response from daemon\n");
            return 1;
        }
        
        if (strncmp(response, "OK:", 3) == 0) {
            if (verbose) {
                printf("Location captured successfully!\n");
                printf("Data: %s\n", response + 3);
            }
            printf("%s\n", outputPath);
            return 0;
        } else if (strncmp(response, "ERROR:", 6) == 0) {
            fprintf(stderr, "Error: %s\n", response + 6);
            return 1;
        } else {
            fprintf(stderr, "Error: Unknown response from daemon\n");
            return 1;
        }
    }
}
