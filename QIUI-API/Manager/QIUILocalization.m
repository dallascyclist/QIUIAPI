//
//  QIUILocalization.m
//  QIUI-API
//
//  Created by MrWizard on 2026/2/8.
//

#import "QIUILocalization.h"

@interface QIUILocalization ()
@property (nonatomic, copy, readwrite) NSString *languageCode;
@property (nonatomic, strong) NSDictionary *strings;
@end

@implementation QIUILocalization

+ (instancetype)shared {
    static QIUILocalization *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[QIUILocalization alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [self detectLanguage];
        [self loadStrings];
    }
    return self;
}

#pragma mark - Language Detection

- (void)detectLanguage {
    NSString *preferred = [[NSLocale preferredLanguages] firstObject];
    NSString *lower = [preferred lowercaseString];

    if ([lower hasPrefix:@"zh"]) {
        _languageCode = @"zh-Hans";
    } else {
        _languageCode = @"en";
    }

    NSLog(@"[i18n] Detected language: %@ (from: %@)", _languageCode, preferred);
}

#pragma mark - String Catalog

- (void)loadStrings {
    _strings = @{

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // Chinese (zh-Hans) — default / fallback language
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    @"zh-Hans": @{

        // ── BLE Manager (HKBabyBluetoothManager) ──
        @"ble.connectSuccess":      @"[蓝牙] 连接成功。",
        @"ble.connectFail":         @"[蓝牙] 连接失败。",
        @"ble.disconnect":          @"[蓝牙] 与设备断开连接：%@",
        @"ble.writeFail":           @"[蓝牙] 写入失败，特征值为空。",
        @"ble.scanStarted":         @"[蓝牙] 开始扫描...",
        @"ble.scanStopped":         @"[蓝牙] 停止扫描。",
        @"ble.deviceDiscovered":    @"[蓝牙] 发现设备：%@ 信号：%@",
        @"ble.writeSent":           @"[蓝牙] 已发送数据到设备。",
        @"ble.readValue":           @"[蓝牙] 接收到数据：%@",

        // ── Scan View (APIBuletoothListViewController) ──
        @"scan.viewLoaded":         @"[蓝牙视图] 已加载",
        @"scan.startScan":          @"[蓝牙] 开始扫描",
        @"scan.stopScan":           @"[蓝牙] 停止扫描",
        @"scan.bluetoothClosed":    @"[蓝牙] 系统蓝牙关闭",
        @"scan.bluetoothOpen":      @"[蓝牙] 系统蓝牙开启",
        @"scan.rowSelected":        @"[蓝牙] 已选择行，停止扫描",
        @"scan.macExtracted":       @"[蓝牙] 提取的MAC地址: %@",
        @"scan.peripheralAdded":    @"[蓝牙] 外设已添加至列表",
        @"scan.scanningDevices":    @"[蓝牙] 正在扫描设备...",
        @"scan.noManufacturerData": @"[蓝牙] 无厂商数据，跳过",
        @"scan.foundPeripheral":    @"[蓝牙] 发现外设",
        @"scan.invalidMACData":     @"[蓝牙] MAC数据无效",
        @"scan.reloadingTable":     @"[蓝牙] 刷新设备列表",

        // ── API / Network (APIHomeViewController) ──
        @"api.checkNetwork":        @"请检查网络连接是否正常",
        @"api.networkError":        @"网络错误：%@",
        @"api.connectionSuccess":   @"连接成功",
        @"api.connectionFailed":    @"连接失败",
        @"api.disconnect":          @"设备已断开",
        @"api.deviceInfoError":     @"获取设备信息失败",
        @"api.tokenFetched":        @"获取 Token 成功",
        @"api.deviceTokenTitle":    @"设备 TOKEN",
        @"api.apiTokenTitle":       @"API TOKEN",
        @"api.ok":                  @"确认",
        @"api.deviceInfoTitle":     @"设备信息",
        @"api.addDeviceInfoError":  @"添加设备信息失败",
        @"api.getTokenError":       @"获取令牌失败",

        // ── Step Validation ──
        @"step.required":           @"需要前置步骤",
        @"step.needToken":          @"请先获取API Token（步骤1）",
        @"step.needDevice":         @"请先选择设备（步骤2）",
        @"step.needBind":           @"请先绑定或查询设备（步骤3/4）",
        @"step.needConnect":        @"请先连接设备（步骤5）",
        @"step.needHandshake":      @"Token握手未完成，请等待BLE握手或重新连接（步骤5）",
        @"step.alreadyBound":       @"如设备已绑定，请使用步骤4（查询）代替。",

        // ── Command Results ──
        @"cmd.commandFailed":       @"命令失败",
        @"cmd.decryptFailed":       @"解密失败",
        @"cmd.handshakeOK":         @"握手成功",
        @"cmd.handshakeComplete":   @"Token握手完成！\n\n电量：%@\n解锁中：%@",
        @"cmd.actionSuccess":       @"%@ 成功",
        @"cmd.actionDetail":        @"%@ 命令已发送！\n\n电量：%@\n解锁中：%@",
        @"cmd.noTokenReturned":     @"已连接但未返回设备Token，设备可能需要激活。",
        @"cmd.unlock":              @"解锁",
        @"cmd.lock":                @"上锁",

        // ── Progress HUD ──
        @"hud.connecting":          @"连接中...",
        @"hud.fetchingToken":       @"已连接。\n正在获取设备Token...",
        @"hud.bleHandshake":        @"Token已收到。\nBLE握手中...",
        @"hud.validating":          @"设备已响应。\n正在验证会话...",
        @"hud.sendingCommand":      @"正在发送命令...",
    },

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // English
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    @"en": @{

        // ── BLE Manager (HKBabyBluetoothManager) ──
        @"ble.connectSuccess":      @"[BLE] Connected successfully.",
        @"ble.connectFail":         @"[BLE] Failed to connect.",
        @"ble.disconnect":          @"[BLE] Disconnected from device: %@",
        @"ble.writeFail":           @"[BLE] Write failed. Characteristic not found.",
        @"ble.scanStarted":         @"[BLE] Started scanning...",
        @"ble.scanStopped":         @"[BLE] Stopped scanning.",
        @"ble.deviceDiscovered":    @"[BLE] Discovered device: %@ RSSI: %@",
        @"ble.writeSent":           @"[BLE] Sent data to peripheral.",
        @"ble.readValue":           @"[BLE] Received data: %@",

        // ── Scan View (APIBuletoothListViewController) ──
        @"scan.viewLoaded":         @"[BLE View] Loaded",
        @"scan.startScan":          @"[BLE] Started scanning",
        @"scan.stopScan":           @"[BLE] Stopped scanning",
        @"scan.bluetoothClosed":    @"[BLE] System Bluetooth OFF",
        @"scan.bluetoothOpen":      @"[BLE] System Bluetooth ON",
        @"scan.rowSelected":        @"[BLE] Row selected, stopping scan",
        @"scan.macExtracted":       @"[BLE] Extracted MAC: %@",
        @"scan.peripheralAdded":    @"[BLE] Peripheral added to list",
        @"scan.scanningDevices":    @"[BLE] Scanning for devices...",
        @"scan.noManufacturerData": @"[BLE] No manufacturer data, skipping",
        @"scan.foundPeripheral":    @"[BLE] Found peripheral",
        @"scan.invalidMACData":     @"[BLE] Invalid MAC data",
        @"scan.reloadingTable":     @"[BLE] Reloading device list",

        // ── API / Network (APIHomeViewController) ──
        @"api.checkNetwork":        @"Please check your network connection.",
        @"api.networkError":        @"Network error: %@",
        @"api.connectionSuccess":   @"Connection successful.",
        @"api.connectionFailed":    @"Connection failed.",
        @"api.disconnect":          @"Disconnected from device.",
        @"api.deviceInfoError":     @"Unable to fetch device info.",
        @"api.tokenFetched":        @"Token fetched successfully.",
        @"api.deviceTokenTitle":    @"Device Token",
        @"api.apiTokenTitle":       @"API TOKEN",
        @"api.ok":                  @"OK",
        @"api.deviceInfoTitle":     @"Device Info",
        @"api.addDeviceInfoError":  @"Failed to add device info.",
        @"api.getTokenError":       @"Failed to retrieve token.",

        // ── Step Validation ──
        @"step.required":           @"Step Required",
        @"step.needToken":          @"Get API Token first (Step 1)",
        @"step.needDevice":         @"Select a device first (Step 2)",
        @"step.needBind":           @"Bind or Query device first (Step 3/4)",
        @"step.needConnect":        @"Connect to device first (Step 5)",
        @"step.needHandshake":      @"Token handshake not complete. Wait for BLE handshake or reconnect (Step 5)",
        @"step.alreadyBound":       @"If device is already bound, use Step 4 (Query) instead.",

        // ── Command Results ──
        @"cmd.commandFailed":       @"Command Failed",
        @"cmd.decryptFailed":       @"Decrypt Failed",
        @"cmd.handshakeOK":         @"Handshake OK",
        @"cmd.handshakeComplete":   @"Token handshake complete!\n\nBattery: %@\nUnlocking: %@",
        @"cmd.actionSuccess":       @"%@ Success",
        @"cmd.actionDetail":        @"%@ command sent!\n\nBattery: %@\nUnlocking: %@",
        @"cmd.noTokenReturned":     @"Connected but no device token returned. Device may need activation.",
        @"cmd.unlock":              @"Unlock",
        @"cmd.lock":                @"Lock",

        // ── Progress HUD ──
        @"hud.connecting":          @"Connecting...",
        @"hud.fetchingToken":       @"Connected.\nFetching device token...",
        @"hud.bleHandshake":        @"Token received.\nBLE handshake...",
        @"hud.validating":          @"Device responded.\nValidating session...",
        @"hud.sendingCommand":      @"Requesting command...",
    }

    }; // end _strings
}

#pragma mark - Lookup

- (NSString *)localizedString:(NSString *)key {
    // Try detected language first
    NSString *value = _strings[_languageCode][key];
    if (value) return value;

    // Fallback to Chinese (default/complete language)
    value = _strings[@"zh-Hans"][key];
    if (value) return value;

    // Last resort: return raw key
    return key;
}

@end
