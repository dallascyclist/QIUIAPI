# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Git Identity

This is a **DallasCyclist** project. The local git config is set to:
- `user.name`: `DallasCyclist`
- `user.email`: `5ea1ff40@opayq.com`

**NEVER use the `doug-davis-teliax` account for commits, pushes, or any git operations in this repo.**

- **Remote**: `git@github.com-personal:dallascyclist/QIUI-API.git` (uses `github.com-personal` SSH alias mapped to `~/.ssh/id_ed25519_5ea1ff40@opayq.com`)

## Project Overview

QIUI-API is an **Objective-C iOS demo app** for the QIUI OpenAPI platform. It demonstrates connecting to QIUI Bluetooth hardware devices (smart locks/key pods) via BLE, authenticating through the QIUI cloud API, and sending lock/unlock commands. This is a reference implementation for third-party developers integrating QIUI devices.

## Build & Run

- **Open**: `QIUI-API.xcworkspace` (NOT `.xcodeproj` — CocoaPods requires the workspace)
- **Install dependencies**: `cd /Users/dougd/V1/QIUIAPI && pod install`
- **Scheme**: `QIUI-API` (single scheme, Debug/Release configs)
- **Target**: iOS device (BLE scanning requires a physical device, not Simulator)
- **Tests**: `QIUI-APITests` (unit), `QIUI-APIUITests` (UI) — standard XCTest, run via Xcode

## Architecture

**Pattern**: MVC with singleton managers. No MVVM, no Combine, no SwiftUI — pure Objective-C with XIB-based UI.

### Source Layout (`QIUI-API/`)

```
HOME/二代钥匙盒/          # UI layer ("2nd Gen Key Pod")
  VIEW CONTROLLER/        # APIHomeViewController (main 7-button workflow)
                          # APIBuletoothListViewController (BLE scan/select)
  VIEW/                   # BuletoothListCell (table cell + XIB)

Manager/
  蓝牙/HKBLE/             # HKBabyBluetoothManager — singleton BLE manager
                          # HKPeripheralInfo — peripheral model
  AES加密方式/             # AESCipher — AES-256-CBC encryption (currently disabled)
  Json处理/               # NSDictionary+JMJson, NSMutableDictionary+JMJson — safe JSON categories
```

### Data Flow

The app follows a strict sequential workflow (buttons 1-7 in `APIHomeViewController`):

1. **Get Platform Token** → OAuth2 client_credentials → stores `platformApiToken`
2. **Select BLE Device** → Push to scanner, notification returns `bluetoothAddress` + `peripheral`
3. **Bind Device** → POST MAC address to cloud → stores `serialNumber`, `typeId`
4. **Query Device** → Fetch device metadata from cloud
5. **Get Device Token** → Exchange for `deviceToken`, then initiates BLE connection
6. **Unlock** → Fetch command from API → send via BLE write to `FFF1`
7. **Lock** → Same pattern as unlock

### Key Communication Patterns

- **BLE Manager** uses `HKBabyBluetoothManageDelegate` protocol for connection/data callbacks
- **Device Selection** uses `NSNotificationCenter` (notification name: `connectToySynchronize`)
- **API calls** use AFNetworking with manual `NSMutableURLRequest` construction and `SBJson5Writer` for serialization

### BLE Details

- Service UUID: `FFF0`, Write: `FFF1`, Read: `FFF2`
- Device filter prefixes: `qiui`, `QIUI`, `OKU`, `FEE7`, `FFF0`, `A6ED0201`, `FDAA`, `FEE5`
- Write type: `CBCharacteristicWriteWithoutResponse`
- MAC address extracted from manufacturer data in advertisement (byte ordering varies by typeId)

## API Configuration

- **Production base**: `https://openapi.qiuitoy.com`
- **Dev base**: `http://192.168.31.163:8115`
- Toggle via `kUseProduction` flag in `APIHomeViewController.m:29`
- All endpoints require `Environment` header (`TEST`, `PRODUCT`, etc.)
- Authenticated endpoints require `Authorization` header with `platformApiToken`
- API responses use `code: "200"` for success (string comparison, not integer)

## Dependencies (CocoaPods)

| Pod | Version | Purpose |
|-----|---------|---------|
| AFNetworking | 4.0.1 | HTTP networking |
| BabyBluetooth | 0.7.0 | CoreBluetooth wrapper |
| MBProgressHUD | 1.2.0 | Loading indicators |
| SBJson | 5.0.3 | JSON serialization |

## Important Notes

- **Chinese folder names**: Directory names use Chinese characters (蓝牙 = Bluetooth, AES加密方式 = AES encryption, Json处理 = JSON handling, 二代钥匙盒 = 2nd Gen Key Pod). Use exact names in file paths.
- **Encryption disabled**: AES encryption for Bluetooth addresses was intentionally removed (commit "取消加解密"). The `EncryptedBluetoothAddress()` function exists but its output is not used — plain MAC addresses are sent instead.
- **Bilingual logging**: Both `APIHomeViewController` and `HKBabyBluetoothManager` use English `[BLE]`/`[HTTP]` prefix logging. The localization helper `L()` supports `en` and `zh-Hans`.
- **Unused code**: `ViewController.h/m` (root) is unused. `Classes/JTNavigationController/` is empty.
- **API documentation**: `Docs/` contains 18 PDF files covering each API endpoint (API Token, Lock, Unlock, MQTT, Scheduled operations, etc.).
