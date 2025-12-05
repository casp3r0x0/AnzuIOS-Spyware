# Beacon - Anzu Device Management CLI Tool

A Theos-based CLI tool for iOS rootless jailbroken devices that manages device registration and command polling.

## Features

- **First-run registration**: Executes `/tmp/anzu/sysinfo` and sends JSON output to the server
- **Persistent state**: Tracks registration status to avoid duplicate registrations
- **Command polling**: Continuously pings server every 1 second for commands
- **Serial number tracking**: Extracts and uses device serial number for identification

## Building

Make sure you have Theos installed and configured. Then:

```bash
make clean
make package
```

## Installation

Install the generated `.deb` package on your jailbroken iOS device:

```bash
dpkg -i packages/com.anzu.beacon_1.0.0_iphoneos-arm.deb
```

## Usage

```bash
beacon <host> <port>
```

**Example:**
```bash
beacon 192.168.1.100 8080
```

This will:
1. On first run: Execute `/tmp/anzu/sysinfo` and POST the JSON to `http://192.168.1.100:8080/client/register`
2. Start polling `http://192.168.1.100:8080/client/command/<serial_number>` every 1 second

## API Endpoints

### Registration (First Run)
- **Method**: POST
- **URL**: `http://<host>:<port>/client/register`
- **Body**: JSON output from `/tmp/anzu/sysinfo`

### Command Polling
- **Method**: GET
- **URL**: `http://<host>:<port>/client/command/<serial_number>`
- **Interval**: Every 1 second

## State File

Registration state is stored at: `/var/mobile/Library/Preferences/com.anzu.beacon.registered`

To force re-registration, delete this file and restart the tool.

## Requirements

- iOS 14.0 or later
- Rootless jailbreak
- `/tmp/anzu/sysinfo` executable must be present
- Network connectivity to the server

## License

Copyright © 2025 Anzu
