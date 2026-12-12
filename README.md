# Kaiman Observer

[![CI](https://github.com/lucasgabrielbritosilveira/KaimanObserver/actions/workflows/ci.yml/badge.svg)](https://github.com/lucasgabrielbritosilveira/KaimanObserver/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/lucasgabrielbritosilveira/KaimanObserver)](https://github.com/lucasgabrielbritosilveira/KaimanObserver/releases)
[![License: GPL v3](https://img.shields.io/github/license/lucasgabrielbritosilveira/KaimanObserver)](LICENSE)

Real-time monitoring for **Linux** computers on your local network directly from your phone (Android) or browser (Web).

The project is split into two components:
- **Backend (`Backend/`)**: lightweight **Go** agent that reads metrics directly from the Linux kernel (`/proc` and `/sys`) and streams them over **WebSocket**.
- **Frontend (`Frontend/`)**: **Flutter** client app that connects to one or more Linux machines on your local network to display CPU usage/temperature, RAM consumption, and GPU metrics in real time.

---

## Features

- Monitor multiple Linux machines on the local network simultaneously.
- On-demand real-time WebSocket streaming (`/ws`) — the backend only polls hardware sensors when at least one client is connected.
- Collected metrics:
  - **CPU**: total usage (%), per-core frequency, and temperature (current, min, max, and average).
  - **RAM**: used and total memory (in GiB, based on `MemAvailable`).
  - **GPU**: VRAM usage, temperature, and power draw in Watts *(for GPUs exposing DRM/sysfs `mem_info_vram_*`, such as AMD GPUs running `amdgpu`)*.
- Built-in connection test before saving a computer in the app.
- Local persistence of saved computers, with editing, removal, and per-device monitoring toggle.
- HTTP healthcheck endpoint (`GET /health`) and ready-to-use `systemd` service unit for background execution.

---

## Requirements & Compatibility

| Component | Requirements |
| --- | --- |
| **Backend (end user)** | Linux (`amd64` or `arm64`). Zero runtime dependencies (static binary). |
| **Backend (building from source)** | Go `1.26+` and `make`. |
| **Android App (end user)** | Android device on the same local network as the monitored Linux PC. |
| **Frontend (building from source)** | Flutter `stable` (Dart `>=3.13.2`), Java `21` (for Android builds). |

> **Note on Linux sensors:**
> - **CPU temperature**: reads `hwmon` sensors from `k10temp`, `coretemp`, `zenpower`, or `cpu_thermal`.
> - **GPU**: reads `/sys/class/drm/card*/device/mem_info_vram_*` and `hwmon` (compatible with AMD/DRM GPUs). On systems without a supported GPU (such as headless servers, integrated Intel graphics, or proprietary NVIDIA drivers), GPU values default safely to zero without affecting CPU and RAM monitoring.

---

## Quick Start (via GitHub Releases)

The easiest way to run **Kaiman Observer** is to download prebuilt binaries from the [**Releases**](https://github.com/lucasgabrielbritosilveira/KaimanObserver/releases) page.

### 1. Install and run the Backend on Linux

1. Download the archive for your architecture from **Releases**:
   - `kaiman-observer-vX.Y.Z-linux-amd64.tar.gz` (x86_64 PCs and servers)
   - `kaiman-observer-vX.Y.Z-linux-arm64.tar.gz` (ARM64 / Raspberry Pi)
2. Extract and run it directly:
   ```bash
   tar -xzf kaiman-observer-v*-linux-amd64.tar.gz
   cd kaiman-observer-v*-linux-amd64
   ./kaiman-observer
   ```
3. *(Optional)* Install as a `systemd` service to start automatically at boot:
   ```bash
   sudo install -Dm755 kaiman-observer /usr/local/bin/kaiman-observer
   sudo install -Dm644 kaiman-observer.service /etc/systemd/system/kaiman-observer.service
   sudo systemctl daemon-reload
   sudo systemctl enable --now kaiman-observer.service
   ```
   Check service status and logs with:
   ```bash
   systemctl status kaiman-observer.service
   journalctl -u kaiman-observer.service -f
   ```

### 2. Open the Firewall port and find your local IP

By default, the backend listens on port `8080/tcp`. If your Linux machine uses a firewall, allow inbound connections on your local network:

```bash
# Ubuntu / Debian (UFW)
sudo ufw allow 8080/tcp

# Fedora / RHEL (firewalld)
sudo firewall-cmd --add-port=8080/tcp --permanent
sudo firewall-cmd --reload
```

Verify the server is running and get the machine's local IP address:

```bash
curl http://localhost:8080/health
# {"status":"ok"}

hostname -I
```

### 3. Install the Android App

1. Download the APK from [**Releases**](https://github.com/lucasgabrielbritosilveira/KaimanObserver/releases):
   - `kaiman-observer-vX.Y.Z-android-arm64-v8a.apk` — **recommended** for most modern Android phones;
   - `kaiman-observer-vX.Y.Z-android-armeabi-v7a.apk` — 32-bit Android devices;
   - `kaiman-observer-vX.Y.Z-android-x86_64.apk` — emulators / x86_64 devices.
2. Install the APK on your device (allow installation from unknown sources if prompted).
3. Make sure your phone is connected to the **same Wi-Fi/LAN** as your Linux computer:
   - Open **Kaiman Observer** and tap the **`+`** button.
   - Enter a **Name**, the **IP address** returned by `hostname -I`, and the **Port** (`8080`).
   - Tap **Test connection**, then **Save**.

---

## Backend Configuration

The backend supports command-line flags and environment variables:

| Flag / Env Var | Default | Description |
| --- | --- | --- |
| `-addr` / `KAIMAN_ADDR` | `:8080` | HTTP/WebSocket listen address and port (e.g. `:9090` or `192.168.1.20:8080`). |
| `-interval` | `1s` | Metrics collection and broadcast interval. |

Example running on a custom port with a 2-second update interval:

```bash
./kaiman-observer -addr :9090 -interval 2s
```

To customize the port when running via `systemd`, create a drop-in override with `sudo systemctl edit kaiman-observer.service`:

```ini
[Service]
Environment="KAIMAN_ADDR=:9090"
```

Then restart the service:

```bash
sudo systemctl restart kaiman-observer.service
```

---

## Development & Building from Source

Clone the repository:

```bash
git clone https://github.com/lucasgabrielbritosilveira/KaimanObserver.git
cd KaimanObserver
```

The root [Makefile](Makefile) provides shortcuts for all common tasks (`make help` lists them all).

### Backend (Go)

```bash
# Run in development mode
make backend-run

# Static analysis and tests
make backend-vet
make backend-test

# Build optimized static binary (dist/kaiman-observer)
make backend-build

# Cross-compile for linux/amd64 and linux/arm64 (dist/)
make backend-build-all

# Build and install systemd service
sudo make install-service

# Remove systemd service
sudo make uninstall-service
```

### Frontend (Flutter)

```bash
# Fetch dependencies
make frontend-deps

# Static analysis and tests
make frontend-analyze
make frontend-test

# Run locally (Android device, emulator, or Chrome/Web)
cd Frontend && flutter run

# Build release APKs split per ABI
make frontend-apk

# Build Web release bundle
make frontend-web
```

---

## WebSocket Protocol (`/ws`)

When connected to `ws://<IP>:<PORT>/ws`, the server broadcasts JSON payloads periodically in the following format:

```json
{
  "CPU_INFO": {
    "CpuTotal": 24.5,
    "CpuCores": 12,
    "CoreFreqs": [3.6, 3.8, 3.7],
    "TempCurrent": 54.2,
    "TempMin": 48.0,
    "TempMax": 67.5,
    "TempAvg": 53.1
  },
  "RAM_INFO": {
    "RamUsed": 7.8,
    "RamTotal": 31.3
  },
  "GPU_INFO": {
    "GpuWatts": 38.4,
    "GpuTemp": 51.0,
    "GpuVramUsed": 2.4,
    "GpuVramTotal": 12.0
  }
}
```

---

## Project Structure

```text
KaimanObserver/
├── Backend/                        # Go server (/proc & /sys collector + WebSocket)
│   ├── go.mod
│   ├── main.go
│   └── main_test.go
├── Frontend/                       # Flutter client app (Android & Web)
│   ├── lib/
│   │   ├── main.dart
│   │   ├── theme.dart
│   │   ├── models/                 # Computer and ComputerStats
│   │   ├── services/               # WebSocketService and ComputerStorage
│   │   └── screens/                # Screens and widgets (cards and gauges)
│   ├── test/                       # Unit and widget tests
│   ├── android/
│   └── web/
├── packaging/
│   └── kaiman-observer.service     # Hardened Linux systemd service unit
├── .github/
│   ├── dependabot.yml              # Grouped weekly dependency updates
│   └── workflows/
│       ├── ci.yml                  # CI (Go + Flutter) on push/PR
│       └── release.yml             # Automated Releases on v* tags
└── Makefile                        # Standardized build/test/install commands
```

---

## CI/CD & Releases

- **CI ([ci.yml](.github/workflows/ci.yml))**: runs automatically on `push` and `pull_request` to `main`, verifying `go mod tidy`, `go vet`, `go test`, Linux builds (`amd64`/`arm64`), `flutter analyze`, `flutter test`, and Android APK compilation.
- **Release ([release.yml](.github/workflows/release.yml))**: pushing a `v*` tag builds and publishes the Linux `.tar.gz` archives, per-ABI Android APKs, and `SHA256SUMS.txt` on the **Releases** page:
  ```bash
  git tag v1.0.0
  git push origin v1.0.0
  ```
- **Android Release Signing (optional)**: to sign release APKs with your own keystore on GitHub Actions, configure these repository secrets under *Settings → Secrets and variables → Actions*:
  - `ANDROID_KEYSTORE_BASE64` (`base64 -w 0 release-keystore.jks`)
  - `ANDROID_KEYSTORE_PASSWORD`
  - `ANDROID_KEY_ALIAS`
  - `ANDROID_KEY_PASSWORD`

  For local signed builds, create `Frontend/android/key.properties` (ignored by `.gitignore`) with `storePassword`, `keyPassword`, `keyAlias`, and `storeFile`.

---

## License

Distributed under the **GNU General Public License v3.0**. See [LICENSE](LICENSE) for details.
