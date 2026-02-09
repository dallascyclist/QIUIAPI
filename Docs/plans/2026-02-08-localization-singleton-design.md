# Design: Unified Localization Singleton

## Problem

Three files each contain their own inline localization dictionaries and `L()` functions:

- `HKBabyBluetoothManager.m` — 9 BLE log keys, flat `en`/`zh` dicts, `LocalizedMessage()` function
- `APIBuletoothListViewController.m` — 7 scan keys, nested `en`/`zh-Hans` dict, `LocalizedMessages()` function
- `APIHomeViewController.m` — 12 UI/API keys, nested `en`/`zh-Hans` dict, `LocalizedMessages()` function

Additionally, ~18 hardcoded English strings bypass localization entirely (alert titles, step validation messages, progress HUD text). Three network handlers swallow errors with log-only output and no UI feedback.

Debugging in mixed Chinese/English console output is difficult because language detection re-runs on every `L()` call and the dictionaries are scattered across files.

## Design

### QIUILocalization Singleton

New files: `QIUI-API/Manager/QIUILocalization.h` and `QIUILocalization.m`

```objc
@interface QIUILocalization : NSObject

+ (instancetype)shared;

@property (nonatomic, copy, readonly) NSString *languageCode;

- (NSString *)localizedString:(NSString *)key;

@end

#define L(key) [[QIUILocalization shared] localizedString:(key)]
```

### Language Detection (Phase 3)

Runs once in singleton `init`:

1. Read `[NSLocale preferredLanguages].firstObject`
2. Lowercase and check prefix
3. `zh*` → `@"zh-Hans"`, everything else → `@"en"`
4. Cache in `self.languageCode`

No runtime switching — detected at launch, cached for session.

### Fallback Chain

`detected_lang[key]` → `zh-Hans[key]` → raw key

Chinese (`zh-Hans`) is the default/complete language. English is fully populated but Chinese is the fallback because the codebase and API responses are Chinese-first.

### String Catalog (Phase 2)

All strings organized by key prefix:

| Prefix | Source | Count | Description |
|--------|--------|-------|-------------|
| `ble.*` | HKBabyBluetoothManager | 9 | BLE connection/read/write log messages |
| `scan.*` | APIBuletoothListViewController | 7 | Scan view log messages |
| `api.*` | APIHomeViewController | 12 | Network result / UI alert messages |
| `step.*` | APIHomeViewController | ~8 | Prerequisite validation alerts |
| `cmd.*` | APIHomeViewController | ~6 | Command result alerts (success/fail) |
| `hud.*` | APIHomeViewController | ~5 | MBProgressHUD status text |

Both `en` and `zh-Hans` dictionaries will be fully populated. Any Chinese-only strings get English translations; any English-only strings get Chinese translations.

### Swallowed Error Fixes (Phase 1)

Three network completion handlers missing `if (error)` guards:

1. **selectorBtn1** (Get API Token) — line 304
2. **selectorBtn3** (Bind Device) — line 389
3. **selectorBtn4** (Query Device) — line 456

Fix: Add `if (error) { showAlert + return; }` before parsing `responseObject`. Uses new key `api.networkError`.

### Adding a New Language

Add a third top-level key (e.g., `@"ja"`) to the dictionary in `QIUILocalization.m`. Partial translations are fine — missing keys fall through to `zh-Hans`.

## Files Modified

| File | Action |
|------|--------|
| `QIUI-API/Manager/QIUILocalization.h` | **NEW** — singleton header + `L()` macro |
| `QIUI-API/Manager/QIUILocalization.m` | **NEW** — singleton impl, language detection, full string catalog |
| `QIUI-API/HOME/.../APIHomeViewController.m` | Remove inline `LocalizedMessages()`, `L()`, `API_LANG_KEY`. Replace all hardcoded strings with `L()`. Add 3 error guards. |
| `QIUI-API/HOME/.../APIBuletoothListViewController.m` | Remove inline `LocalizedMessages()`, `L()`. Import `QIUILocalization.h`. |
| `QIUI-API/Manager/蓝牙/HKBLE/HKBabyBluetoothManager.m` | Remove inline `LocalizedMessage()`, `L()` macro. Import `QIUILocalization.h`. |

## Verification

1. Build: `xcodebuild -workspace QIUI-API.xcworkspace -scheme QIUI-API -destination 'id=00008140-0005549101C0801C' build`
2. Deploy + launch on device
3. Test: All 8 buttons produce localized alerts
4. Test: Network errors show actual error detail (disconnect WiFi, try Step 1)
5. Test: Console logs are bilingual based on device language
