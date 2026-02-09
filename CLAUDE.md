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
  VIEW CONTROLLER/        # APIHomeViewController (main 8-button workflow + XIB)
                          # APIBuletoothListViewController (BLE scan/select)
  VIEW/                   # BuletoothListCell (table cell + XIB)

Manager/
  QIUILocalization.h/.m   # Singleton localization — bilingual string catalog (zh-Hans + en)
  蓝牙/HKBLE/             # HKBabyBluetoothManager — singleton BLE manager
                          # HKPeripheralInfo — peripheral model
  AES加密方式/             # AESCipher — AES-256-CBC encryption (currently disabled)
  Json处理/               # NSDictionary+JMJson, NSMutableDictionary+JMJson — safe JSON categories
```

### Data Flow

The app follows a strict sequential workflow (buttons 1–8 in `APIHomeViewController`):

1. **Get Platform Token** → OAuth2 `client_credentials` → stores `platformApiToken`
2. **Scan Devices** → Push to BLE scanner, notification returns `bluetoothAddress` + `peripheral`
3. **Bind Device** → POST MAC address to cloud → stores `serialNumber`, `typeId` (skip if already bound)
4. **Query Device** → Fetch device metadata from cloud (use this instead of Bind for already-bound devices)
5. **Connect + Handshake** → BLE connect → fetch device token → **Gen3 BLE handshake** (see below) → session validated
6. **Unlock** → Fetch unlock command from API → write to BLE → read response → decrypt via API
7. **Lock** → Same pattern as unlock
8. **Disconnect** → Cancel all BLE connections

### Gen3 BLE Handshake Protocol

The device (Cag Ink III, typeId 10) requires a **challenge-response handshake** before lock/unlock commands are accepted. This happens automatically in Step 5:

```
App                         Cloud API                      BLE Device
 |                              |                              |
 |-- buildCellMatePro4GTokenCmd -->|                           |
 |<-- hex token command --------|                              |
 |                              |                              |
 |-- write hex bytes to 36F5 -------------------------------->|
 |<-- notification on 36F6 (device response) -----------------|
 |                              |                              |
 |-- decryBluetoothCommand ---->|                              |
 |   (lockCommand + serialNum)  |                              |
 |<-- {battery, isUnlocking} ---|                              |
 |                              |                              |
 | Token is now "active" — lock/unlock API calls will succeed  |
```

**Key details:**
- The token hex string from the API is a **BLE command**, not just an auth token — it must be written to the device as raw bytes (hex-to-NSData conversion)
- The device responds via BLE notification on characteristic `36F6`
- That response is sent to `decryBluetoothCommand` API which validates the session and returns device state
- Without this handshake, lock/unlock API calls fail with error 500031 "device token invalid"
- Lock/unlock commands follow the same pattern: API returns hex command → write to BLE → read response → decrypt

**State tracking:** `BLEPendingOperation` enum tracks what the app is waiting for (`BLEPendingTokenHandshake`, `BLEPendingUnlock`, `BLEPendingLock`). The `readData:` delegate routes BLE responses to `sendDecryptCommand:` based on this state.

### Key Communication Patterns

- **BLE Manager** uses `HKBabyBluetoothManageDelegate` protocol for connection/data callbacks
- **BLE Read** delegate method `readData:` receives NSData from device notifications on read characteristic
- **Device Selection** uses `NSNotificationCenter` (notification name: `connectToySynchronize`)
- **API calls** use AFNetworking with manual `NSMutableURLRequest` construction and `SBJson5Writer` for serialization
- **Progress HUD** (`MBProgressHUD`) shows status during multi-step BLE handshake: "Connecting..." → "Fetching token..." → "BLE handshake..." → "Validating session..."

### BLE Details (Gen3 — Cag Ink III)

- Service UUID: `FEE7`, Write: `36F5`, Read: `36F6`
- Data format: hex strings from API must be converted to raw bytes via `dataFromHexString:`; BLE responses converted back via `hexStringFromData:`
- Device filter prefixes: `qiui`, `QIUI`, `OKU`, `FEE7`, `FFF0`, `A6ED0201`, `FDAA`, `FEE5`
- Write type: `CBCharacteristicWriteWithoutResponse`
- MAC address extracted from manufacturer data in advertisement (byte ordering varies by typeId)
- **Note**: Gen2 KeyPod devices use different UUIDs (`FFF0`/`FFF1`/`FFF2`) — this app currently targets Gen3 only

### API Endpoints (CellMate / Gen3)

| Key | Endpoint Path |
|-----|---------------|
| `getToken` | `/system/api/device/common/getPlatformApiToken` |
| `addDevice` | `/system/api/platform/device/addDeviceInfo` |
| `queryDevice` | `/system/api/platform/device/queryDeviceInfo` |
| `getDeviceToken` | `/system/api/device/cellMate/bluetooth/buildCellMatePro4GTokenCmd` |
| `getUnlockCmd` | `/system/api/device/cellMate/bluetooth/buildCellMatePro4GUnLockCmd` |
| `getLockCmd` | `/system/api/device/cellMate/bluetooth/buildCellMatePro4GLockCmd` |
| `decryptCmd` | `/system/api/device/cellMate/decryBluetoothCommand` |

**Note**: Earlier code used KeyPod endpoints (`keyPod/getKeyPodUnlockCmd` etc.) which are for a different product line. CellMate endpoints are required for Gen3/Cag Ink devices.

## API Configuration

- **Production base**: `https://openapi.qiuitoy.com`
- **Dev base**: `http://192.168.31.163:8115`
- Toggle via `kUseProduction` flag in `APIHomeViewController.m:29`
- All endpoints require `Environment` header (`TEST`, `PRODUCT`, etc.)
- Authenticated endpoints require `Authorization` header with `platformApiToken`
- API responses use `code: "200"` for success (string comparison, not integer)
- **Error response format inconsistency**: Success responses use `"message"` key, error responses sometimes use `"msg"` key. Always check both: `json[@"message"] ?: json[@"msg"]`
- **Decrypt API** uses `code: 0` for success (not `200`), so check for both

## Dependencies (CocoaPods)

| Pod | Version | Purpose |
|-----|---------|---------|
| AFNetworking | 4.0.1 | HTTP networking |
| BabyBluetooth | 0.7.0 | CoreBluetooth wrapper |
| MBProgressHUD | 1.2.0 | Loading indicators |
| SBJson | 5.0.3 | JSON serialization |

## Localization

All bilingual strings (UI alerts, HUD progress text, console log messages) are managed by the `QIUILocalization` singleton.

### Usage

```objc
#import "QIUILocalization.h"

// The L() macro is a drop-in convenience:
NSString *msg = L(@"api.checkNetwork");     // → "请检查网络连接是否正常" or "Please check your network connection."
NSLog(L(@"ble.deviceDiscovered"), name, rssi); // Format strings with %@ work normally
```

### How It Works

- **Singleton**: `[QIUILocalization shared]` — initialized on first access
- **Language detection**: Runs once in `init`, checks `[NSLocale preferredLanguages]`. Prefix `zh` → `zh-Hans`, everything else → `en`. Cached for the session.
- **Fallback chain**: `detected_lang[key]` → `zh-Hans[key]` → raw key. Chinese is the default/complete language because the codebase and API are Chinese-first.
- **`L()` macro**: Defined in `QIUILocalization.h` as `#define L(key) [[QIUILocalization shared] localizedString:(key)]`. Imported by all source files.

### String Key Prefixes

| Prefix | Source file | Description |
|--------|------------|-------------|
| `ble.*` | HKBabyBluetoothManager | BLE connection/read/write log messages |
| `scan.*` | APIBuletoothListViewController | Scan view log messages |
| `api.*` | APIHomeViewController | Network result / UI alert messages |
| `step.*` | APIHomeViewController | Prerequisite validation alerts |
| `cmd.*` | APIHomeViewController | Command result alerts (success/fail) |
| `hud.*` | APIHomeViewController | MBProgressHUD status text |

### Adding Strings

Add new keys to both `zh-Hans` and `en` dictionaries in `QIUILocalization.m`. Follow the prefix convention. Missing keys in `en` will fall through to `zh-Hans` automatically.

### Adding a New Language

Add a third top-level key (e.g., `@"ja"`) to the `_strings` dictionary in `QIUILocalization.m`. Partial translations are fine — missing keys fall through to `zh-Hans`. Update `detectLanguage` to map the new language prefix.

## Important Notes

- **Chinese folder names**: Directory names use Chinese characters (蓝牙 = Bluetooth, AES加密方式 = AES encryption, Json处理 = JSON handling, 二代钥匙盒 = 2nd Gen Key Pod). Use exact names in file paths.
- **Encryption disabled**: AES encryption for Bluetooth addresses was intentionally removed (commit "取消加解密"). The `EncryptedBluetoothAddress()` function exists but its output is not used — plain MAC addresses are sent instead.
- **Localization**: All user-facing and log strings are centralized in `QIUILocalization` singleton (`Manager/QIUILocalization.h/.m`). See **Localization** section below for details.
- **XIB outlet mismatch**: The XIB has 8 buttons but only 7 `btn` IBOutlets (`btn1`–`btn7`). Button 4 (visual, "Query Device") has `selectorBtn4` action but NO `btn4` outlet — `btn4` outlet is wired to visual button 5 instead. **Do not set button titles via outlets** — use the XIB directly or find buttons by tag/action. The `selectorBtnN:` actions ARE correctly wired 1:1.
- **Unused code**: `ViewController.h/m` (root) is unused. `Classes/JTNavigationController/` is empty.
- **API documentation**: `Docs/` contains 18 PDF files covering each API endpoint (API Token, Lock, Unlock, MQTT, Scheduled operations, etc.).
- **Developer portal**: Gen3 documentation at `https://developers.qiuitoy.com/Gen3Home` (SPA, requires browser to render). Reference iOS repo: `github.com/GZguanshiwei/QIUIAPI`.
