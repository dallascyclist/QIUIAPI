# ARCHITECTURE.md

Comprehensive architecture reference for the QIUI-API iOS application. The running codebase is the source of truth.

---

## System Overview

QIUI-API is an Objective-C iOS app that controls QIUI Bluetooth hardware (smart locks, key pods) through a hybrid cloud+BLE architecture. The app never generates device commands locally — all commands are fetched from the QIUI cloud API and then forwarded to the physical device over Bluetooth Low Energy.

```
┌─────────────┐     HTTPS/JSON      ┌──────────────────┐
│  iOS App    │ ◄──────────────────► │  QIUI Cloud API  │
│  (this app) │                      │  openapi.qiuitoy │
└──────┬──────┘                      └──────────────────┘
       │
       │  BLE (FFF0/FFF1/FFF2)
       │
┌──────▼──────┐
│ QIUI Device │
│ (Key Pod /  │
│  Smart Lock)│
└─────────────┘
```

The app does NOT generate BLE commands itself. Every command (lock, unlock, shock, etc.) is:
1. Requested from the cloud API with device identifiers
2. Returned as an opaque string in the API response `data` field
3. Sent verbatim to the device via BLE write characteristic `FFF1`

---

## Authentication Flow

Two-tier token system:

```
┌──────────────┐  clientId + grantType   ┌─────────────────────┐
│              │ ──────────────────────►  │ getPlatformApiToken  │
│  Platform    │                          │                     │
│  API Token   │ ◄──────────────────────  │ Returns:            │
│  (12h TTL)   │   platformApiToken       │  platformApiToken   │
│              │   expiresTime            │  expiresTime        │
└──────┬───────┘                          └─────────────────────┘
       │
       │  Used as Authorization header for all subsequent calls
       │
       ▼
┌──────────────┐  bluetoothAddress +     ┌─────────────────────┐
│              │  serialNumber + typeId   │ getDeviceToken      │
│  Device      │ ──────────────────────► │                     │
│  Token       │                          │ Returns:            │
│  (per-conn)  │ ◄──────────────────────  │  deviceToken        │
│              │   deviceToken (string)   │  (changes each      │
└──────────────┘                          │   connection)       │
                                          └─────────────────────┘
```

- **Platform API Token**: OAuth2 `client_credentials` grant. Valid 12 hours. Same token works for TEST and PRODUCT environments.
- **Device Token**: Per-connection token. Changes every time the device connects. Must be obtained after BLE connection to the device's UUID is established. Sent to device as first BLE message after connection.
- **Refresh**: Use `refreshPlatformApiToken` endpoint with the old token in the `Authorization` header before it expires.

---

## Complete API Reference

**Base URL**: `https://openapi.qiuitoy.com`

All endpoints are `POST` with `Content-Type: application/json`. All require `Environment` header.

### Common Headers

| Header | Required | Values | Notes |
|--------|----------|--------|-------|
| `Content-Type` | Yes | `application/json` | All requests |
| `Environment` | Yes | `TEST`, `PRODUCT` | Determines environment |
| `Authorization` | Most | `<platformApiToken>` | Not needed for getPlatformApiToken |

### Common Response Format

```json
{
  "code": 0,
  "data": { ... },
  "message": ""
}
```

### Error Codes

| Code | Description | Action |
|------|-------------|--------|
| 200 | Success | — |
| 400 | Bad parameters / validation failed | Check request body |
| 401 | Token expired or not logged in | Re-authenticate |
| 403 | No permissions | Contact administrator |
| 404 | No data found | Check request |
| 500 | Server error | Retry or contact support |

---

### API Service Endpoints

#### 1. Get Platform API Token
```
POST /system/api/device/common/getPlatformApiToken
```
No Authorization header needed.

| Param | Location | Type | Description |
|-------|----------|------|-------------|
| clientId | body | string | Your client ID |
| grantType | body | string | Always `client_credentials` |

**Response data**: `{ "platformApiToken": "...", "expiresTime": 0 }`

**Code**: `selectorBtn1` in `APIHomeViewController.m:166`

---

#### 2. Refresh Platform API Token
```
POST /system/api/device/common/refreshPlatformApiToken
```
| Param | Location | Type | Description |
|-------|----------|------|-------------|
| Authorization | header | string | Old (current) API token |
| clientId | body | string | Your client ID |
| grantType | body | string | Always `client_credentials` |

**Response data**: `{ "platformApiToken": "...", "expiresTime": 0 }`

**Code**: Not yet implemented in codebase.

---

#### 3. Platform Bind Device
```
POST /system/api/platform/device/addDeviceInfo
```
Binds a device to the platform. Only bound devices can receive commands.

| Param | Location | Type | Description |
|-------|----------|------|-------------|
| Authorization | header | string | API token |
| bluetoothAddress | body | string | MAC address (e.g. `00:11:22:33:FF:EE`) |

**Response data**:
```json
{
  "bluetoothAddress": "", "createBy": "", "createTime": "",
  "environmentType": 0, "iccid": "", "id": 0, "remark": "",
  "serialNumber": "", "typeId": 0, "updateBy": "",
  "updateTime": "", "userId": 0
}
```

**Code**: `selectorBtn3` in `APIHomeViewController.m:232`

---

#### 4. Query Bound Device Information
```
POST /system/api/platform/device/queryDeviceInfo
```
| Param | Location | Type | Description |
|-------|----------|------|-------------|
| Authorization | header | string | API token |
| bluetoothAddress | body | string | MAC address |

**Response data**: Same structure as bind response.

**Code**: `selectorBtn4` in `APIHomeViewController.m:310`

---

### Bluetooth Command Endpoints

All Bluetooth command endpoints share a common pattern:
- Require `Authorization` and `Environment` headers
- Accept device identifiers in the body
- Return an opaque command string in `data` to send via BLE

#### 5. Get Device Token
```
POST /system/api/device/common/getDeviceToken
```
Token changes every connection. Call after BLE connection established.

| Param | Location | Type | Description |
|-------|----------|------|-------------|
| bluetoothAddress | body | string | MAC address |
| serialNumber | body | string | Device serial |
| typeId | body | string | Device type |

**Response data**: string (the device token)

**Code**: `selectorBtn5` in `APIHomeViewController.m:367`

**Note**: The API docs show a different URL path (`/system/api/device/cellMate/bluetooth/buildCellMatePro4GTokenCmd`) than what the codebase uses (`/system/api/device/common/getDeviceToken`). The codebase URL is the source of truth.

---

#### 6. Get Unlock Command
```
POST /system/api/device/keyPod/getKeyPodUnlockCmd
```
| Param | Location | Type | Description |
|-------|----------|------|-------------|
| bluetoothAddress | body | string | MAC address |
| serialNumber | body | string | Device serial |
| typeId | body | string | Device type |

**Response data**: string (BLE command to send)

**Code**: `selectorBtn6` → `sendLockCommandWithURL:` in `APIHomeViewController.m:424`

**API Docs alternative URL**: `/system/api/device/cellMate/bluetooth/buildCellMatePro4GUnLockCmd`

---

#### 7. Get Lock Command
```
POST /system/api/device/keyPod/getKeyPodLockCmd
```
Same parameters as unlock.

**Code**: `selectorBtn7` → `sendLockCommandWithURL:` in `APIHomeViewController.m:429`

**API Docs alternative URL**: `/system/api/device/cellMate/bluetooth/buildCellMatePro4GLockCmd`

---

#### 8. Decrypt Bluetooth Command
```
POST /system/api/device/cellMate/bluetooth/decryBluetoothCommand
```
Decrypts a command string returned by the device over BLE.

| Param | Location | Type | Description |
|-------|----------|------|-------------|
| lockCommand | body | string | Encrypted command from device |
| serialNumber | body | string | Device serial |

**Response data**: `{ "battery": 0, "commentType": "", "isUnlocking": true }`

**Code**: Not yet implemented in codebase.

---

#### 9. Scheduled Unlock
```
POST /system/api/device/cellMate/bluetooth/buildCellMateProTimingUnlock
```
| Param | Location | Type | Description |
|-------|----------|------|-------------|
| shockVolt | body | int32 | Voltage level 0–4 |
| timingDuration | body | int32 | Duration 1–8640000 seconds (max ~100 days) |
| basicDeviceApiReq.bluetoothAddress | body | string | MAC address |
| basicDeviceApiReq.serialNumber | body | string | Device serial |
| basicDeviceApiReq.typeId | body | int32 | Device type (e.g. 10) |

**Code**: Not yet implemented in codebase.

---

#### 10. Clear Timed Unlock
```
POST /system/api/device/cellMate/bluetooth/buildCellMateProClearTimingUnlock
```
Standard device params (`bluetoothAddress`, `serialNumber`, `typeId`).

**Code**: Not yet implemented in codebase.

---

#### 11. Scheduled Electric Shock
```
POST /system/api/device/cellMate/bluetooth/buildToyTimingElectricShock
```
| Param | Location | Type | Description |
|-------|----------|------|-------------|
| shockDuration | body | int32 | Duration 1–5 seconds |
| shockModel | body | int32 | Mode 1–3 |
| shockVolt | body | int32 | Level 0–4 |
| timingDuration | body | int32 | Timing 1–8640000 seconds |
| basicDeviceApiReq.* | body | — | Standard device params |

**Code**: Not yet implemented in codebase.

---

#### 12. Clear Timed Shock
```
POST /system/api/device/cellMate/bluetooth/buildClearAllElectricShockCmd
```
Standard device params.

**Code**: Not yet implemented in codebase.

---

#### 13. Shock for One Second
```
POST /system/api/device/cellMate/bluetooth/buildCellMateProShockImmediately
```
| Param | Location | Type | Description |
|-------|----------|------|-------------|
| shockModel | body | int32 | Mode 1–3 |
| shockVolt | body | int32 | Level 0–4 |
| basicDeviceApiReq.* | body | — | Standard device params |

**Code**: Not yet implemented in codebase.

---

#### 14. Shock for Five Seconds
```
POST /system/api/device/cellMate/bluetooth/buildCellMateProShockContinuedFi[ve]
```
Same params as shock for one second.

**Code**: Not yet implemented in codebase.

---

#### 15. Stop All Shocks
```
POST /system/api/device/cellMate/bluetooth/buildCellMateProStopAllShockCmd
```
Standard device params.

**Code**: Not yet implemented in codebase.

---

#### 16. Set Screen Orientation
```
POST /system/api/device/cellMate/bluetooth/buildDisplayDirectionCmd
```
| Param | Location | Type | Description |
|-------|----------|------|-------------|
| direction | body | int32 | 0 = Forward, 1 = Reverse |
| basicDeviceApiReq.* | body | — | Standard device params |

**Code**: Not yet implemented in codebase.

---

#### 17. Set MQTT Service
```
POST /system/api/device/cellMate/bluetooth/buildServerIpAndPortCmd
```
Standard device params. Configures MQTT connection on the device.

**Code**: Not yet implemented in codebase.

---

#### 18. Set Working Mode
```
POST /system/api/device/cellMate/bluetooth/buildCellMatePro4GWorkModelCmd
```
| Param | Location | Type | Description |
|-------|----------|------|-------------|
| workStatus | body | int32 | 00 = Off, 01 = Long Connection, 02 = Periodic Connection |
| basicDeviceApiReq.* | body | — | Standard device params |

**Code**: Not yet implemented in codebase.

---

## App Workflow (As Implemented)

### Complete Sequence Diagram

```
User          APIHomeVC        QIUI Cloud API       BLE Manager       Device
 │                │                  │                    │               │
 │─ Btn1 ────────►│                  │                    │               │
 │                │── POST getToken─►│                    │               │
 │                │◄─ platformToken──│                    │               │
 │                │                  │                    │               │
 │─ Btn2 ────────►│                  │                    │               │
 │                │── push BLE list─►│                    │               │
 │                │   (scan starts)  │                    │               │
 │─ select device─│◄─ notification ──│                    │               │
 │                │  (MAC + periph)  │                    │               │
 │                │                  │                    │               │
 │─ Btn3 ────────►│                  │                    │               │
 │                │── POST addDevice►│                    │               │
 │                │◄─ serialNumber,──│                    │               │
 │                │   typeId         │                    │               │
 │                │                  │                    │               │
 │─ Btn4 ────────►│                  │                    │               │
 │                │── POST query ───►│                    │               │
 │                │◄─ device info ──-│                    │               │
 │                │                  │                    │               │
 │─ Btn5 ────────►│                  │                    │               │
 │                │── POST getDevTkn►│                    │               │
 │                │◄─ deviceToken ───│                    │               │
 │                │                  │   connectPeripheral│               │
 │                │─────────────────────────────────────►│               │
 │                │                  │   discover services│               │
 │                │                  │                    │──────────────►│
 │                │                  │   connectSuccess   │               │
 │                │◄─────────────────────────────────────│               │
 │                │                  │   write deviceToken│               │
 │                │─────────────────────────────────────►│──── FFF1 ───►│
 │                │                  │                    │               │
 │─ Btn6 ────────►│                  │                    │               │
 │                │── POST unlock ──►│                    │               │
 │                │◄─ command str ───│                    │               │
 │                │                  │   write command    │               │
 │                │─────────────────────────────────────►│──── FFF1 ───►│
 │                │                  │                    │               │
 │─ Btn7 ────────►│                  │                    │               │
 │                │── POST lock ────►│                    │               │
 │                │◄─ command str ───│                    │               │
 │                │                  │   write command    │               │
 │                │─────────────────────────────────────►│──── FFF1 ───►│
```

### State Dependencies Between Steps

| Step | Requires | Produces | Stored In |
|------|----------|----------|-----------|
| Btn1 (Get Token) | `clientId` | `platformApiToken`, `expiresTime` | `_platformApiToken`, `_expiresTime` |
| Btn2 (Scan) | — | `bluetoothAddress`, `peripheral` | `_bluetoothAddress`, `_peripheral` |
| Btn3 (Bind) | `platformApiToken`, `bluetoothAddress` | `serialNumber`, `typeId` | `_serialNumber`, `_typeId` |
| Btn4 (Query) | `platformApiToken`, `bluetoothAddress` | `serialNumber`, `typeId` | `_serialNumber`, `_typeId` |
| Btn5 (Device Token) | `platformApiToken`, `bluetoothAddress`, `serialNumber`, `typeId`, `peripheral` | `deviceToken` + BLE connection | `_deviceToken`, `_babyMgr` |
| Btn6 (Unlock) | `platformApiToken`, `bluetoothAddress`, `serialNumber`, `typeId` + active BLE | command sent to device | — |
| Btn7 (Lock) | Same as Btn6 | command sent to device | — |

---

## Source File Reference

### APIHomeViewController.m (504 lines)
Primary controller. Owns the full API workflow and BLE command relay.

| Method | Line | Purpose |
|--------|------|---------|
| `EncryptedBluetoothAddress()` | 25 | AES-encrypt a MAC address (currently unused) |
| `APIEndpoints()` | 31 | Returns prod/dev URL dictionary based on `kUseProduction` flag |
| `LocalizedMessages()` | 63 | EN/ZH string tables for UI alerts |
| `L()` | 96 | Locale-aware string lookup |
| `viewDidLoad` | 125 | Layout adjustment + notification observer for device selection |
| `connectToySynchronize:` | 139 | Notification handler — receives selected device MAC + peripheral |
| `connectSuccess` | 148 | BLE delegate — sets UUIDs (FFF0/FFF1/FFF2), sends deviceToken |
| `connectFailed` | 156 | BLE delegate — logs failure |
| `disconnectPeripheral:` | 160 | BLE delegate — logs disconnect |
| `selectorBtn1:` | 166 | HTTP: Get platform API token |
| `selectorBtn2:` | 226 | Navigation: Push BLE scanner |
| `selectorBtn3:` | 232 | HTTP: Bind device (POST bluetoothAddress) |
| `selectorBtn4:` | 310 | HTTP: Query device info |
| `selectorBtn5:` | 367 | HTTP: Get device token + initiate BLE connection |
| `selectorBtn6:` | 424 | HTTP: Get unlock command → send via BLE |
| `selectorBtn7:` | 429 | HTTP: Get lock command → send via BLE |
| `selectorBtn8:` | 434 | BLE: Disconnect all peripherals |
| `sendLockCommandWithURL:` | 442 | Shared HTTP handler for lock/unlock — sends API response to BLE |
| `functionUnsend:` | 486 | Sends a UTF-8 string to BLE device via `write:` |

### APIBuletoothListViewController.m (213 lines)
BLE device scanner and MAC address extractor.

| Method | Line | Purpose |
|--------|------|---------|
| `viewDidLoad` | 60 | Init table, register cell NIB, start BLE scan |
| `viewDidDisappear:` | 80 | Stop scanning |
| `tableView:cellForRowAtIndexPath:` | 92 | Configure cell, wire up connect button block |
| `tableView:didSelectRowAtIndexPath:` | 117 | Stop scan on row tap |
| `systemBluetoothClose` | 124 | Delegate: BT off |
| `sysytemBluetoothOpen` | 128 | Delegate: BT on → restart scan |
| `getScanResultPeripherals:` | 133 | Core scan handler — extracts MAC from manufacturer data bytes |
| `requestNetwork:info:` | 202 | Add device to datasource and reload table |

**MAC extraction logic** (lines 148–193): Reads `kCBAdvDataManufacturerData` bytes, extracts 6 bytes for MAC address. Byte offset and ordering depend on `_typeId`:
- typeId 4 or 9: bytes 3–8, reversed order
- typeId 6: bytes 0–5, normal order
- Default: bytes 2–7, normal order

### HKBabyBluetoothManager.m (307 lines)
Singleton BLE abstraction layer wrapping `BabyBluetooth`.

| Method | Line | Purpose |
|--------|------|---------|
| `sharedManager` | 66 | Singleton accessor |
| `initBabyBluetooth` | 83 | Create BabyBluetooth instance, wire delegates |
| `babyBluetoothDelegate` | 90 | Configure all BLE callbacks (scan filter, connect, disconnect, characteristics, read) |
| `startScanPeripheral` | 200 | Begin BLE scan |
| `stopScanPeripheral` | 206 | Cancel scan, clear peripheral array |
| `scanResultPeripheral:advertisementData:rssi:` | 212 | Dedup and store discovered peripherals |
| `connectPeripheral:` | 230 | Cancel existing connections, connect to selected peripheral |
| `connectSuccess` | 245 | Forward connection success to delegate |
| `connectFailed` | 252 | Forward connection failure to delegate |
| `disconnectPeripheral:` | 259 | Forward disconnect to delegate |
| `getCurrentPeripherals` | 265 | Return list of connected peripherals |
| `searchServerAndCharacteristicUUID` | 269 | Re-discover services on current peripheral |
| `disconnectAllPeripherals` | 280 | Cancel all connections |
| `disconnectLastPeripheral:` | 284 | Cancel specific connection |
| `write:` | 288 | Write data to device (WriteWithoutResponse on FFF1) |
| `readData:` | 299 | Handle incoming BLE data from FFF2 |

**Scan filter** (lines 101–116): Accepts peripherals by name prefix (`qiui`, `QIUI`, `OKU`) or by advertised service UUID (`FEE7`, `FFF0`, `A6ED0201`, `FDAA`, `FEE5`).

**Characteristic discovery** (lines 155–175): Matches service UUID against `serverUUIDString`. Properties bitmask `0xC` = writable, `0x10` = notify-capable. Special handling for `isTAILS` devices requiring exact UUID match on write characteristic.

### AESCipher.m (114 lines)
AES-256-CBC encryption/decryption.

| Function | Purpose |
|----------|---------|
| `cipherOperation()` | Core CCCrypt wrapper (encrypt or decrypt) |
| `aesEncryptString(content, key)` | String → AES → Base64 |
| `aesDecryptString(content, key)` | Base64 → AES → String |
| `aesEncryptData(data, key)` | Raw data encrypt |
| `aesDecryptData(data, key)` | Raw data decrypt |
| `+aesEncryptString:key:` | Class method wrapper for encrypt |
| `+aesDecryptString:key:` | Class method wrapper for decrypt |

Config: IV = `0123456789abcdef`, key size = 32 bytes, PKCS7 padding.

**Status**: Encryption is compiled but functionally disabled — `EncryptedBluetoothAddress()` output is never used.

### NSDictionary+JMJson.m (51 lines)
| Method | Purpose |
|--------|---------|
| `getJsonValue:` | Safe value extraction with nil/NSNull→empty string, double formatting to 2 decimal places |
| `isPureInt:` | Check if string is integer |
| `isPureDouble:` | Check if string is double |
| `isPureFloat:` | Check if string is float |

### NSMutableDictionary+JMJson.m (17 lines)
| Method | Purpose |
|--------|---------|
| `setJsonValue:key:` | Safe set — converts nil values to empty string, ignores nil/empty keys |

### BuletoothListCell.m (39 lines)
| Method | Purpose |
|--------|---------|
| `setBlueData:` | Set cell label text from `bluetoothAddress` key |
| `selectorConnectBtn:` | IBAction — fires `checkConnectBtnBlock` with device info dict |

---

## BLE Protocol Details

### Service & Characteristic UUIDs

| UUID | Role | Properties |
|------|------|------------|
| `FFF0` | Primary service | — |
| `FFF1` | Write characteristic | Write Without Response |
| `FFF2` | Read characteristic | Notify |

### Device Name Prefixes (Scan Filter)

| Prefix | Device Family |
|--------|--------------|
| `qiui` | QIUI standard |
| `QIUI` | QIUI standard (uppercase) |
| `OKU` | OKU series |
| `FEE7` | Service UUID filter |
| `FFF0` | Key Pod service |
| `A6ED0201` | SP series |
| `FDAA` | IIKEY series |
| `FEE5` | TAILS series |

### BLE Message Flow

1. **After connection**: Device token (UTF-8 string) is written to `FFF1` via `functionUnsend:`
2. **Commands**: API response `data` string is UTF-8 encoded and written to `FFF1` via `functionUnsend:` → `write:`
3. **Responses**: Device sends data via notifications on `FFF2`, received in `readData:`
4. **Write type**: `CBCharacteristicWriteWithoutResponse` — no acknowledgment from device

### Manufacturer Data → MAC Address

Advertisement data contains `kCBAdvDataManufacturerData`. MAC extraction:

```
Default (most devices):  bytes[2..7]  → AA:BB:CC:DD:EE:FF  (normal order)
typeId 4 or 9:           bytes[3..8]  → FF:EE:DD:CC:BB:AA  (reversed)
typeId 6:                bytes[0..5]  → AA:BB:CC:DD:EE:FF  (normal order)
```

---

## Configuration

### Environment Toggle

`APIHomeViewController.m:29`:
```objc
static BOOL const kUseProduction = YES;
```
- `YES` → `https://openapi.qiuitoy.com`
- `NO` → `http://192.168.31.163:8115`

The `APIEndpoints()` function at line 31 maps logical names to full URLs based on this flag. However, the button handlers currently use hardcoded production URLs directly rather than going through `APIEndpoints()`.

### AES Encryption (Disabled)

Key: `4DDC49E7D9A648348B5844E2479C5B22` (line 26)
IV: `0123456789abcdef` (fixed in AESCipher.m)

Intentionally disabled per commit `667ac35` ("取消加解密"). The bind endpoint now receives plain MAC addresses.

---

## Unimplemented API Features

The following endpoints are documented in `Docs/` PDFs but have no corresponding code in the app:

| Feature | Endpoint | PDF |
|---------|----------|-----|
| Refresh Token | `refreshPlatformApiToken` | Refresh API.pdf |
| Decrypt BLE Response | `decryBluetoothCommand` | Decrypt Bluetooth.pdf |
| Scheduled Unlock | `buildCellMateProTimingUnlock` | Scheduled Unlock.pdf |
| Clear Timed Unlock | `buildCellMateProClearTimingUnlock` | Clear Timed Lock.pdf |
| Scheduled Shock | `buildToyTimingElectricShock` | Schedule Shock.pdf |
| Clear Timed Shock | `buildClearAllElectricShockCmd` | Clear Timed Shock.pdf |
| Shock 1 Second | `buildCellMateProShockImmediately` | Shock for one second.pdf |
| Shock 5 Seconds | `buildCellMateProShockContinuedFi` | Shock for 5 seconds.pdf |
| Stop All Shocks | `buildCellMateProStopAllShockCmd` | Stop Shocks.pdf |
| Screen Orientation | `buildDisplayDirectionCmd` | screen orientation.pdf |
| MQTT Service | `buildServerIpAndPortCmd` | MQTT.pdf |
| Working Mode | `buildCellMatePro4GWorkModelCmd` | working mode.pdf |

### Parameter Reference for Unimplemented Endpoints

**Shock parameters**:
- `shockVolt`: 0–4 (voltage level)
- `shockModel`: 1–3 (shock mode)
- `shockDuration`: 1–5 seconds

**Timing parameters**:
- `timingDuration`: 1–8640000 seconds (max ~100 days)

**Working mode values**:
- `00`: Off
- `01`: Long Connection
- `02`: Periodic Connection

**Screen direction**:
- `0`: Forward
- `1`: Reverse

**Nested device params** (for endpoints using `basicDeviceApiReq`):
```json
{
  "basicDeviceApiReq": {
    "bluetoothAddress": "00:11:22:33:FF:EE",
    "serialNumber": "QIUIrjJb07523964",
    "typeId": 10
  }
}
```

---

## Known Issues & Discrepancies

1. **Hardcoded URLs**: Button handlers use hardcoded production URLs instead of the `APIEndpoints()` lookup function that was set up for exactly this purpose.

2. **URL path mismatch with docs**: The app uses `/system/api/device/keyPod/getKeyPodUnlockCmd` and `getKeyPodLockCmd`, while the API docs reference `/system/api/device/cellMate/bluetooth/buildCellMatePro4GUnLockCmd` and `buildCellMatePro4GLockCmd`. Both may work — the app's URLs are the source of truth since the code runs successfully.

3. **`APIEndpoints()` unused**: The endpoint dictionary is defined but never called by any button handler.

4. **`typeId` in scan controller**: `_typeId` is used in MAC extraction logic (line 162) but is never set in `APIBuletoothListViewController` — it defaults to `0`, which means MAC extraction always uses the default byte range (2–7). The typeId-specific branches (4/6/9) are unreachable.

5. **Encryption disabled**: `EncryptedBluetoothAddress()` is called at line 253 but its return value is discarded. Plain MAC is sent instead.

6. **Response code comparison**: API responses check `code` as string `@"200"`, but the API docs show `code` as `integer(int64)`. The `stringWithFormat:@"%@"` conversion makes this work, but it's fragile.

7. **No token refresh logic**: Platform API token expires after 12 hours but there's no automatic refresh mechanism.

8. **`readData:` from BLE unused**: The delegate method exists but `APIHomeViewController` doesn't implement it — device responses are received but not processed.

9. **Stale trailing semicolon**: `APIHomeViewController.m:499` has an orphan `;` after `write:`.
