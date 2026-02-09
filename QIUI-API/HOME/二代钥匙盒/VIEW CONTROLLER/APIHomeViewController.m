//
//  APIHomeViewController.m
//  QIUI-API
//  Refactored by MrWizard
//

#define XP_StatusBarAndNavigationBarHeight  (XP_iPhoneX ? 92.f : 64.f)
#define XP_iPhoneX \
({BOOL isPhoneX = NO;\
if (@available(iOS 11.0, *)) {\
isPhoneX = [[UIApplication sharedApplication] delegate].window.safeAreaInsets.bottom > 0.0;\
}\
(isPhoneX);})

#import "APIHomeViewController.h"
#import <AFNetworking.h>
#import <MBProgressHUD.h>
#import <SBJson5Writer.h>
#import "NSMutableDictionary+JMJson.h"
#import "HKBabyBluetoothManager.h"
#import "AESCipher.h"
#import "APIBuletoothListViewController.h"

#pragma mark - API Endpoint Configuration
NSString *EncryptedBluetoothAddress(NSString *plainAddress) {
    NSString *key = @"4DDC49E7D9A648348B5844E2479C5B22"; // Move to a constant or config
    return [AESCipher aesEncryptString:plainAddress key:key];
}
static BOOL const kUseProduction = YES;

static NSString *APIBase() {
    return kUseProduction ?
        @"https://openapi.qiuitoy.com" :
        @"http://192.168.31.163:8115";
}

static NSDictionary *APIEndpoints() {
    NSString *base = APIBase();
    return @{
        @"getToken":       [base stringByAppendingString:@"/system/api/device/common/getPlatformApiToken"],
        @"addDevice":      [base stringByAppendingString:@"/system/api/platform/device/addDeviceInfo"],
        @"queryDevice":    [base stringByAppendingString:@"/system/api/platform/device/queryDeviceInfo"],
        @"getDeviceToken": [base stringByAppendingString:@"/system/api/device/cellMate/bluetooth/buildCellMatePro4GTokenCmd"],
        @"getUnlockCmd":   [base stringByAppendingString:@"/system/api/device/cellMate/bluetooth/buildCellMatePro4GUnLockCmd"],
        @"getLockCmd":     [base stringByAppendingString:@"/system/api/device/cellMate/bluetooth/buildCellMatePro4GLockCmd"],
        @"decryptCmd":     [base stringByAppendingString:@"/system/api/device/cellMate/decryBluetoothCommand"]
    };
}

#pragma mark - Localized Strings

#define API_LANG_KEY @"en"

static NSDictionary *LocalizedMessages() {
    return @{
        @"en": @{
            @"checkNetwork": @"Please check your network connection.",
            @"connectionSuccess": @"Connection successful.",
            @"connectionFailed": @"Connection failed.",
            @"disconnect": @"Disconnected from device.",
            @"deviceInfoError": @"Unable to fetch device info.",
            @"tokenFetched": @"Token fetched successfully.",
            @"deviceTokenTitle": @"Device Token",
            @"apiTokenTitle": @"API TOKEN",
            @"ok": @"OK",
            @"deviceInfoTitle": @"Device Info",
            @"addDeviceInfoError": @"Failed to add device info.",
            @"getTokenError": @"Failed to retrieve token."
        },
        @"zh-Hans": @{
            @"checkNetwork": @"请检查网络连接是否正常",
            @"connectionSuccess": @"连接成功",
            @"connectionFailed": @"连接失败",
            @"disconnect": @"设备已断开",
            @"deviceInfoError": @"获取设备信息失败",
            @"tokenFetched": @"获取 Token 成功",
            @"deviceTokenTitle": @"设备 TOKEN",
            @"apiTokenTitle": @"API TOKEN",
            @"ok": @"确认",
            @"deviceInfoTitle": @"设备信息",
            @"addDeviceInfoError": @"添加设备信息失败",
            @"getTokenError": @"获取令牌失败"
        }
    };
}

static NSString *L(NSString *key) {
    NSString *lang = [[NSLocale preferredLanguages].firstObject lowercaseString];
    NSDictionary *langDict = LocalizedMessages()[lang] ?: LocalizedMessages()[API_LANG_KEY];
    return langDict[key] ?: key;
}
typedef NS_ENUM(NSInteger, BLEPendingOperation) {
    BLEPendingNone = 0,
    BLEPendingTokenHandshake,
    BLEPendingUnlock,
    BLEPendingLock
};

@interface APIHomeViewController ()<HKBabyBluetoothManageDelegate>

@property (weak, nonatomic) IBOutlet UIView *mainView;
@property (weak, nonatomic) IBOutlet UIButton *btn1;
@property (weak, nonatomic) IBOutlet UIButton *btn2;
@property (weak, nonatomic) IBOutlet UIButton *btn3;
@property (weak, nonatomic) IBOutlet UIButton *btn4;
@property (weak, nonatomic) IBOutlet UIButton *btn5;
@property (weak, nonatomic) IBOutlet UIButton *btn6;
@property (weak, nonatomic) IBOutlet UIButton *btn7;

@property (copy, nonatomic) NSString *platformApiToken;
@property (copy, nonatomic) NSString *expiresTime;
@property (strong, nonatomic) HKBabyBluetoothManager *babyMgr;
@property (nonatomic, strong) CBPeripheral *peripheral;
@property (copy, nonatomic) NSString *bluetoothAddress;
@property (copy, nonatomic) NSString *serialNumber;
@property (nonatomic, copy) NSString *typeId;
@property (copy, nonatomic) NSString *deviceToken;
@property (nonatomic, assign) BLEPendingOperation pendingBLEOperation;
@property (nonatomic, assign) BOOL tokenHandshakeComplete;

@end

@implementation APIHomeViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    CGRect frame = self.mainView.frame;
    frame.origin.y = XP_StatusBarAndNavigationBarHeight;
    frame.size.height -= XP_StatusBarAndNavigationBarHeight;
    self.mainView.frame = frame;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(connectToySynchronize:)
                                                 name:@"connectToySynchronize"
                                               object:nil];
}

- (void)showProgress:(NSString *)status {
    MBProgressHUD *hud = [MBProgressHUD HUDForView:self.view];
    if (!hud) {
        hud = [MBProgressHUD showHUDAddedTo:self.view animated:YES];
    }
    hud.mode = MBProgressHUDModeIndeterminate;
    hud.label.text = status;
    hud.label.numberOfLines = 0;
}

- (void)connectToySynchronize:(NSNotification *)notification {
    NSDictionary *theData = [notification userInfo];
    _bluetoothAddress = theData[@"bluetoothAddress"];
    HKPeripheralInfo *info = theData[@"peripheralInfo"];
    _peripheral = info.peripheral;
    NSLog(@"[BLE] Selected device: %@ (%@)", _peripheral.name, _bluetoothAddress);
}
#pragma mark - BLE Delegate Methods

- (void)connectSuccess {
    _babyMgr.serverUUIDString = @"FEE7";
    _babyMgr.writeUUIDString = @"36F5";
    _babyMgr.readUUIDString = @"36F6";
    NSLog(@"[BLE] %@ — peripheral: %@ (state=%ld)", L(@"connectionSuccess"), _peripheral.name, (long)_peripheral.state);

    [self showProgress:@"Connected.\nFetching device token..."];
    [self fetchDeviceToken];
}

- (void)fetchDeviceToken {
    NSLog(@"[HTTP] ===== FETCH DEVICE TOKEN =====");
    NSLog(@"[HTTP] BT: %@, SN: %@, typeId: %@", _bluetoothAddress, _serialNumber, _typeId);

    NSMutableDictionary *params = [NSMutableDictionary dictionary];
    [params setJsonValue:_bluetoothAddress key:@"bluetoothAddress"];
    [params setJsonValue:_serialNumber key:@"serialNumber"];
    [params setJsonValue:_typeId key:@"typeId"];

    NSString *urlStr = APIEndpoints()[@"getDeviceToken"];
    SBJson5Writer *writer = [[SBJson5Writer alloc] init];
    NSString *jsonStr = [writer stringWithObject:params];

    NSLog(@"[HTTP] URL: %@", urlStr);
    NSLog(@"[HTTP] Body: %@", jsonStr);

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]
                                                           cachePolicy:0
                                                       timeoutInterval:60];
    request.HTTPMethod = @"POST";
    request.HTTPBody = [jsonStr dataUsingEncoding:NSUTF8StringEncoding];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request addValue:@"TEST" forHTTPHeaderField:@"Environment"];
    [request addValue:_platformApiToken forHTTPHeaderField:@"Authorization"];

    AFHTTPSessionManager *manager = [AFHTTPSessionManager manager];
    manager.responseSerializer = [AFHTTPResponseSerializer serializer];

    [[manager dataTaskWithRequest:request
                   uploadProgress:nil
                 downloadProgress:nil
                completionHandler:^(NSURLResponse *response, id responseObject, NSError *error) {
        [MBProgressHUD hideHUDForView:self.view animated:YES];
        NSHTTPURLResponse *httpResponse = (NSHTTPURLResponse *)response;

        if (error) {
            NSLog(@"[HTTP] Device token network error: %@", error.localizedDescription);
            [self showAlert:L(@"getTokenError") message:error.localizedDescription];
            return;
        }

        NSString *responseStr = [[NSString alloc] initWithData:responseObject encoding:NSUTF8StringEncoding];
        NSLog(@"[HTTP] Device Token HTTP %ld — Response: %@", (long)httpResponse.statusCode, responseStr);

        NSData *data = [responseStr dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *state = [NSString stringWithFormat:@"%@", json[@"code"]];

        if ([state isEqualToString:@"200"]) {
            id tokenData = json[@"data"];
            if (!tokenData || [tokenData isKindOfClass:[NSNull class]] ||
                ([tokenData isKindOfClass:[NSString class]] && [tokenData length] == 0)) {
                NSLog(@"[HTTP] Device token is null/empty");
                _deviceToken = nil;
                [self showAlert:L(@"deviceTokenTitle") message:@"Connected but no device token returned. Device may need activation."];
            } else {
                _deviceToken = [NSString stringWithFormat:@"%@", tokenData];
                NSLog(@"[HTTP] Device token: '%@' (len=%lu) — writing to BLE...",
                      _deviceToken, (unsigned long)_deviceToken.length);

                [self showProgress:@"Token received.\nBLE handshake..."];

                // Write token command to BLE device for handshake
                _pendingBLEOperation = BLEPendingTokenHandshake;
                NSData *cmdData = [self dataFromHexString:_deviceToken];
                NSLog(@"[BLE] Writing token command: %lu bytes → %@", (unsigned long)cmdData.length, cmdData);
                [_babyMgr write:cmdData];
            }
        } else {
            NSString *msg = json[@"message"] ?: json[@"msg"] ?: L(@"getTokenError");
            NSLog(@"[HTTP] Get token error: code=%@, msg=%@", state, msg);
            [self showAlert:L(@"getTokenError") message:[NSString stringWithFormat:@"Code: %@\n%@", state, msg]];
        }
    }] resume];
}

- (void)readData:(NSData *)valueData {
    NSString *hexResponse = [self hexStringFromData:valueData];
    NSLog(@"[BLE] ===== READ DATA =====");
    NSLog(@"[BLE] Raw bytes (%lu): %@", (unsigned long)valueData.length, valueData);
    NSLog(@"[BLE] Hex: %@", hexResponse);
    NSLog(@"[BLE] Pending operation: %ld", (long)_pendingBLEOperation);

    if (_pendingBLEOperation == BLEPendingNone) {
        NSLog(@"[BLE] No pending operation — ignoring initial characteristic read");
        return;
    }

    [self showProgress:@"Device responded.\nValidating session..."];
    [self sendDecryptCommand:hexResponse];
}

- (void)connectFailed {
    NSLog(@"[BLE] %@", L(@"connectionFailed"));
    _pendingBLEOperation = BLEPendingNone;
    [self showAlert:L(@"connectionFailed") message:@"Could not connect to the BLE device."];
}

- (void)disconnectPeripheral:(CBPeripheral *)peripheral {
    NSLog(@"[BLE] %@: %@", L(@"disconnect"), peripheral.name);
    _pendingBLEOperation = BLEPendingNone;
    _tokenHandshakeComplete = NO;
}

#pragma mark - Button Actions

- (IBAction)selectorBtn1:(id)sender {
    NSLog(@"[HTTP] Getting API token...");
    [MBProgressHUD showHUDAddedTo:self.view animated:YES];

    NSMutableDictionary *params = [NSMutableDictionary dictionary];
    // [params setJsonValue:@"Client_C11BAFF8287A495BB339BFF79E18A03E" key:@"clientId"];
    
    [params setJsonValue:@"Client_B592ABDF952C4874868B5ABA91DF65BB" key:@"clientId"];
    [params setJsonValue:@"client_credentials" key:@"grantType"];
    

    NSString *urlStr = @"https://openapi.qiuitoy.com/system/api/device/common/getPlatformApiToken";
    SBJson5Writer *writer = [[SBJson5Writer alloc] init];
    NSString *jsonStr = [writer stringWithObject:params];

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]
                                                           cachePolicy:0
                                                       timeoutInterval:60];
    request.HTTPMethod = @"POST";
    request.HTTPBody = [jsonStr dataUsingEncoding:NSUTF8StringEncoding];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"TEST" forHTTPHeaderField:@"Environment"];

    AFHTTPSessionManager *manager = [AFHTTPSessionManager manager];
    manager.responseSerializer = [AFHTTPResponseSerializer serializer];
    manager.responseSerializer.acceptableContentTypes = [NSSet setWithObjects:@"application/json", @"text/plain", nil];

    [[manager dataTaskWithRequest:request
                   uploadProgress:nil
                 downloadProgress:nil
                completionHandler:^(NSURLResponse *response, id responseObject, NSError *error) {
        NSString *responseStr = [[NSString alloc] initWithData:responseObject encoding:NSUTF8StringEncoding];
        NSLog(@"[HTTP] API Token Response: %@", responseStr);

        NSData *data = [responseStr dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *state = [NSString stringWithFormat:@"%@", json[@"code"]];

        if ([state isEqualToString:@"200"]) {
            NSLog(@"[HTTP] Token Received: %@", _platformApiToken);
            NSDictionary *tokenData = json[@"data"];
            _platformApiToken = tokenData[@"platformApiToken"];
            _expiresTime = [NSString stringWithFormat:@"%@", tokenData[@"expiresTime"]];
            NSLog(@"[HTTP] API Token: %@", _platformApiToken);

            UIAlertController *alert = [UIAlertController alertControllerWithTitle:L(@"apiTokenTitle")
                                                                           message:_platformApiToken
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:L(@"ok")
                                                      style:UIAlertActionStyleDefault
                                                    handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        } else {
            NSString *msg = json[@"message"] ?: json[@"msg"] ?: L(@"checkNetwork");
            NSLog(@"[HTTP] Error: %@", msg);
            [self showAlert:L(@"getTokenError") message:msg];
        }

        [MBProgressHUD hideHUDForView:self.view animated:YES];
    }] resume];
}
- (IBAction)selectorBtn2:(id)sender {
    NSLog(@"[BLE] Navigating to device list...");
    APIBuletoothListViewController *list = [[APIBuletoothListViewController alloc] init];
    [self.navigationController pushViewController:list animated:YES];
}

- (IBAction)selectorBtn3:(id)sender {
    NSLog(@"[DEBUG] selectorBtn3: fired");

    if (!_platformApiToken || [_platformApiToken isEqualToString:@"(null)"]) {
        NSLog(@"[DEBUG] No platform API token.");
        [self showAlert:@"Step Required" message:@"Get API Token first (Step 1)"];
        return;
    }

    if (!_bluetoothAddress || [_bluetoothAddress isEqualToString:@"(null)"]) {
        NSLog(@"[DEBUG] No Bluetooth address.");
        [self showAlert:@"Step Required" message:@"Select a device first (Step 2)"];
        return;
    }

    NSLog(@"[HTTP] Binding device...");
    [MBProgressHUD showHUDAddedTo:self.view animated:YES];
    
    NSLog(@"[DEBUG] Using platformApiToken: %@", _platformApiToken);



    NSMutableDictionary *params = [NSMutableDictionary dictionary];
    NSString *encryptedAddress = EncryptedBluetoothAddress(_bluetoothAddress);
   // [params setJsonValue:encryptedAddress key:@"bluetoothAddress"];

    [params setJsonValue:_bluetoothAddress key:@"bluetoothAddress"];

    NSString *urlStr = @"https://openapi.qiuitoy.com/system/api/platform/device/addDeviceInfo";
    SBJson5Writer *writer = [[SBJson5Writer alloc] init];
    NSString *jsonStr = [writer stringWithObject:params];

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]
                                                           cachePolicy:0
                                                       timeoutInterval:60];
    request.HTTPMethod = @"POST";
    request.HTTPBody = [jsonStr dataUsingEncoding:NSUTF8StringEncoding];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request addValue:@"TEST" forHTTPHeaderField:@"Environment"];
    [request addValue:_platformApiToken forHTTPHeaderField:@"Authorization"];

    AFHTTPSessionManager *manager = [AFHTTPSessionManager manager];
    manager.responseSerializer = [AFHTTPResponseSerializer serializer];
    NSLog(@"[DEBUG] Binding request to: %@", urlStr);
    NSLog(@"[DEBUG] Payload: %@", jsonStr);
    [[manager dataTaskWithRequest:request
                   uploadProgress:nil
                 downloadProgress:nil
                completionHandler:^(NSURLResponse *response, id responseObject, NSError *error) {
        NSString *responseStr = [[NSString alloc] initWithData:responseObject encoding:NSUTF8StringEncoding];
        NSLog(@"[HTTP] Bind Response: %@", responseStr);
     

        NSData *data = [responseStr dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *state = [NSString stringWithFormat:@"%@", json[@"code"]];

        if ([state isEqualToString:@"200"]) {
            NSDictionary *info = json[@"data"];
            _typeId = [NSString stringWithFormat:@"%@", info[@"typeId"]];
            _serialNumber = info[@"serialNumber"];

            NSString *msg = [NSString stringWithFormat:@"createBy:%@ # createTime:%@ # environmentType:%@ # iccid:%@ # serialNumber:%@ # typeId:%@",
                             info[@"createBy"], info[@"createTime"], info[@"environmentType"],
                             info[@"iccid"], _serialNumber, _typeId];

            [self showAlert:L(@"deviceInfoTitle") message:msg];
        } else {
            NSString *msg = json[@"message"] ?: json[@"msg"] ?: L(@"checkNetwork");
            NSLog(@"[HTTP] Bind failed: %@", msg);
            NSString *hint = [NSString stringWithFormat:@"%@\n\nIf device is already bound, use Step 4 (Query) instead.", msg];
            [self showAlert:L(@"addDeviceInfoError") message:hint];
        }

        [MBProgressHUD hideHUDForView:self.view animated:YES];
    }] resume];
}

- (IBAction)selectorBtn4:(id)sender {
    NSLog(@"[HTTP] Fetching device info...");

    if (!_platformApiToken || [_platformApiToken isEqualToString:@"(null)"]) {
        [self showAlert:@"Step Required" message:@"Get API Token first (Step 1)"];
        return;
    }

    if (!_bluetoothAddress || [_bluetoothAddress isEqualToString:@"(null)"]) {
        [self showAlert:@"Step Required" message:@"Select a device first (Step 2)"];
        return;
    }

    [MBProgressHUD showHUDAddedTo:self.view animated:YES];

    NSMutableDictionary *params = [NSMutableDictionary dictionary];
    [params setJsonValue:_bluetoothAddress key:@"bluetoothAddress"];

    NSString *urlStr = @"https://openapi.qiuitoy.com/system/api/platform/device/queryDeviceInfo"; // ✅ Updated
    SBJson5Writer *writer = [[SBJson5Writer alloc] init];
    NSString *jsonStr = [writer stringWithObject:params];

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]
                                                           cachePolicy:0
                                                       timeoutInterval:60];
    request.HTTPMethod = @"POST";
    request.HTTPBody = [jsonStr dataUsingEncoding:NSUTF8StringEncoding];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request addValue:@"TEST" forHTTPHeaderField:@"Environment"];
    [request addValue:_platformApiToken forHTTPHeaderField:@"Authorization"];

    AFHTTPSessionManager *manager = [AFHTTPSessionManager manager];
    manager.responseSerializer = [AFHTTPResponseSerializer serializer];

    [[manager dataTaskWithRequest:request
                   uploadProgress:nil
                 downloadProgress:nil
                completionHandler:^(NSURLResponse *response, id responseObject, NSError *error) {
        NSString *responseStr = [[NSString alloc] initWithData:responseObject encoding:NSUTF8StringEncoding];
        NSLog(@"[HTTP] Device Info Response: %@", responseStr);

        NSData *data = [responseStr dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *state = [NSString stringWithFormat:@"%@", json[@"code"]];

        if ([state isEqualToString:@"200"]) {
            NSDictionary *info = json[@"data"];
            _typeId = [NSString stringWithFormat:@"%@", info[@"typeId"]];
            _serialNumber = info[@"serialNumber"];

            NSString *msg = [NSString stringWithFormat:@"createBy:%@ # createTime:%@ # environmentType:%@ # iccid:%@ # serialNumber:%@ # typeId:%@",
                             info[@"createBy"], info[@"createTime"], info[@"environmentType"],
                             info[@"iccid"], _serialNumber, _typeId];

            [self showAlert:L(@"deviceInfoTitle") message:msg];
        } else {
            NSString *msg = json[@"message"] ?: json[@"msg"] ?: L(@"checkNetwork");
            NSLog(@"[HTTP] Device info error: %@", msg);
            [self showAlert:L(@"deviceInfoError") message:msg];
        }

        [MBProgressHUD hideHUDForView:self.view animated:YES];
    }] resume];
}

- (IBAction)selectorBtn5:(id)sender {
    NSLog(@"[BLE] Connecting to device...");

    if (!_platformApiToken || [_platformApiToken isEqualToString:@"(null)"]) {
        [self showAlert:@"Step Required" message:@"Get API Token first (Step 1)"];
        return;
    }

    if (!_bluetoothAddress || [_bluetoothAddress isEqualToString:@"(null)"]) {
        [self showAlert:@"Step Required" message:@"Select a device first (Step 2)"];
        return;
    }

    if (!_serialNumber || !_typeId) {
        [self showAlert:@"Step Required" message:@"Bind or Query device first (Step 3/4)"];
        return;
    }

    if (!_peripheral) {
        [self showAlert:@"Step Required" message:@"Select a device first (Step 2)"];
        return;
    }

    _tokenHandshakeComplete = NO;
    NSLog(@"[BLE] Will connect to peripheral: %@", _peripheral);

    [self showProgress:@"Connecting to device..."];

    _babyMgr = [HKBabyBluetoothManager sharedManager];
    _babyMgr.delegate = self;
    [_babyMgr connectPeripheral:_peripheral];
}
- (IBAction)selectorBtn6:(id)sender {
    NSLog(@"[HTTP] Sending unlock command...");

    if (!_babyMgr || !_peripheral || _peripheral.state != CBPeripheralStateConnected) {
        [self showAlert:@"Step Required" message:@"Connect to device first (Step 5)"];
        return;
    }

    if (!_tokenHandshakeComplete) {
        [self showAlert:@"Step Required" message:@"Token handshake not complete. Wait for BLE handshake or reconnect (Step 5)"];
        return;
    }

    _pendingBLEOperation = BLEPendingUnlock;
    [self sendLockCommandWithURL:APIEndpoints()[@"getUnlockCmd"]];
}

- (IBAction)selectorBtn7:(id)sender {
    NSLog(@"[HTTP] Sending lock command...");

    if (!_babyMgr || !_peripheral || _peripheral.state != CBPeripheralStateConnected) {
        [self showAlert:@"Step Required" message:@"Connect to device first (Step 5)"];
        return;
    }

    if (!_tokenHandshakeComplete) {
        [self showAlert:@"Step Required" message:@"Token handshake not complete. Wait for BLE handshake or reconnect (Step 5)"];
        return;
    }

    _pendingBLEOperation = BLEPendingLock;
    [self sendLockCommandWithURL:APIEndpoints()[@"getLockCmd"]];
}

- (IBAction)selectorBtn8:(id)sender {
    NSLog(@"[BLE] Disconnecting from all devices.");
    [_babyMgr stopScanPeripheral];
    [_babyMgr disconnectAllPeripherals];
}

#pragma mark - Helper Methods

- (void)showAlert:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:L(@"ok") style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)sendLockCommandWithURL:(NSString *)urlStr {
    [self showProgress:@"Requesting command..."];

    NSMutableDictionary *params = [NSMutableDictionary dictionary];
    [params setJsonValue:_bluetoothAddress key:@"bluetoothAddress"];
    [params setJsonValue:_serialNumber key:@"serialNumber"];
    [params setJsonValue:_typeId key:@"typeId"];
    [params setJsonValue:_deviceToken key:@"deviceToken"];

    SBJson5Writer *writer = [[SBJson5Writer alloc] init];
    NSString *jsonStr = [writer stringWithObject:params];

    NSLog(@"[HTTP] ===== LOCK/UNLOCK REQUEST =====");
    NSLog(@"[HTTP] URL: %@", urlStr);
    NSLog(@"[HTTP] Body: %@", jsonStr);
    NSLog(@"[HTTP] Auth: %@", _platformApiToken);
    NSLog(@"[HTTP] DeviceToken: %@ (len=%lu)", _deviceToken, (unsigned long)_deviceToken.length);
    NSLog(@"[HTTP] BLE connected: %@, peripheral state: %ld",
          _peripheral.name, (long)_peripheral.state);

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]
                                                           cachePolicy:0
                                                       timeoutInterval:60];
    request.HTTPMethod = @"POST";
    request.HTTPBody = [jsonStr dataUsingEncoding:NSUTF8StringEncoding];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request addValue:@"TEST" forHTTPHeaderField:@"Environment"];
    [request addValue:_platformApiToken forHTTPHeaderField:@"Authorization"];

    AFHTTPSessionManager *manager = [AFHTTPSessionManager manager];
    manager.responseSerializer = [AFHTTPResponseSerializer serializer];

    [[manager dataTaskWithRequest:request
                   uploadProgress:nil
                 downloadProgress:nil
                completionHandler:^(NSURLResponse *response, id responseObject, NSError *error) {
        NSHTTPURLResponse *httpResponse = (NSHTTPURLResponse *)response;
        NSString *responseStr = [[NSString alloc] initWithData:responseObject encoding:NSUTF8StringEncoding];

        NSLog(@"[HTTP] ===== LOCK/UNLOCK RESPONSE =====");
        NSLog(@"[HTTP] HTTP Status: %ld", (long)httpResponse.statusCode);
        NSLog(@"[HTTP] Response: %@", responseStr);

        if (error) {
            NSLog(@"[HTTP] Network error: %@", error.localizedDescription);
            NSString *detail = [NSString stringWithFormat:@"Network error: %@\n\nURL: %@", error.localizedDescription, urlStr];
            [self showAlert:@"Command Failed" message:detail];
            [MBProgressHUD hideHUDForView:self.view animated:YES];
            return;
        }

        NSData *data = [responseStr dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *state = [NSString stringWithFormat:@"%@", json[@"code"]];

        if ([state isEqualToString:@"200"]) {
            NSLog(@"[HTTP] Command SUCCESS — data: %@", json[@"data"]);
            [self showProgress:@"Sending to device..."];
            [self functionUnsend:json[@"data"]];
        } else {
            NSString *msg = json[@"message"] ?: json[@"msg"] ?: L(@"checkNetwork");
            NSLog(@"[HTTP] Lock/unlock command failed: code=%@, msg=%@", state, msg);
            NSString *detail = [NSString stringWithFormat:
                @"Code: %@\nMessage: %@\n\n— Request —\nURL: %@\nBT: %@\nSN: %@\ntypeId: %@\ndeviceToken: %@",
                state, msg, urlStr, _bluetoothAddress, _serialNumber, _typeId, _deviceToken];
            [self showAlert:@"Command Failed" message:detail];
        }

        [MBProgressHUD hideHUDForView:self.view animated:YES];
    }] resume];
}
- (void)functionUnsend:(NSString *)hexCommand {
    if (!hexCommand || hexCommand.length == 0) {
        NSLog(@"[BLE] No command to send.");
        return;
    }

    NSData *data = [self dataFromHexString:hexCommand];
    if (!data || data.length == 0) {
        NSLog(@"[BLE] Failed to convert hex command to data.");
        return;
    }

    NSLog(@"[BLE] Writing command: %@ → %lu bytes", hexCommand, (unsigned long)data.length);
    [_babyMgr write:data];
}

#pragma mark - Hex Conversion

- (NSData *)dataFromHexString:(NSString *)hex {
    hex = [hex stringByReplacingOccurrencesOfString:@" " withString:@""];
    NSMutableData *data = [NSMutableData dataWithCapacity:hex.length / 2];
    for (NSUInteger i = 0; i + 1 < hex.length; i += 2) {
        unsigned int byte = 0;
        [[NSScanner scannerWithString:[hex substringWithRange:NSMakeRange(i, 2)]] scanHexInt:&byte];
        uint8_t b = (uint8_t)byte;
        [data appendBytes:&b length:1];
    }
    return data;
}

- (NSString *)hexStringFromData:(NSData *)data {
    const uint8_t *bytes = data.bytes;
    NSMutableString *hex = [NSMutableString stringWithCapacity:data.length * 2];
    for (NSUInteger i = 0; i < data.length; i++) {
        [hex appendFormat:@"%02X", bytes[i]];
    }
    return hex;
}

#pragma mark - Decrypt BLE Command

- (void)sendDecryptCommand:(NSString *)lockCommand {
    NSLog(@"[HTTP] ===== DECRYPT BLE COMMAND =====");
    NSLog(@"[HTTP] lockCommand: %@ (len=%lu)", lockCommand, (unsigned long)lockCommand.length);
    NSLog(@"[HTTP] serialNumber: %@", _serialNumber);
    NSLog(@"[HTTP] pending op: %ld", (long)_pendingBLEOperation);

    NSMutableDictionary *params = [NSMutableDictionary dictionary];
    [params setJsonValue:lockCommand key:@"lockCommand"];
    [params setJsonValue:_serialNumber key:@"serialNumber"];

    NSString *urlStr = APIEndpoints()[@"decryptCmd"];
    SBJson5Writer *writer = [[SBJson5Writer alloc] init];
    NSString *jsonStr = [writer stringWithObject:params];

    NSLog(@"[HTTP] URL: %@", urlStr);
    NSLog(@"[HTTP] Body: %@", jsonStr);

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]
                                                           cachePolicy:0
                                                       timeoutInterval:60];
    request.HTTPMethod = @"POST";
    request.HTTPBody = [jsonStr dataUsingEncoding:NSUTF8StringEncoding];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request addValue:@"TEST" forHTTPHeaderField:@"Environment"];
    [request addValue:_platformApiToken forHTTPHeaderField:@"Authorization"];

    AFHTTPSessionManager *manager = [AFHTTPSessionManager manager];
    manager.responseSerializer = [AFHTTPResponseSerializer serializer];

    BLEPendingOperation op = _pendingBLEOperation;

    [[manager dataTaskWithRequest:request
                   uploadProgress:nil
                 downloadProgress:nil
                completionHandler:^(NSURLResponse *response, id responseObject, NSError *error) {
        NSHTTPURLResponse *httpResponse = (NSHTTPURLResponse *)response;
        [MBProgressHUD hideHUDForView:self.view animated:YES];

        if (error) {
            NSLog(@"[HTTP] Decrypt network error: %@", error.localizedDescription);
            [self showAlert:@"Decrypt Failed" message:error.localizedDescription];
            _pendingBLEOperation = BLEPendingNone;
            return;
        }

        NSString *responseStr = [[NSString alloc] initWithData:responseObject encoding:NSUTF8StringEncoding];
        NSLog(@"[HTTP] Decrypt HTTP %ld — Response: %@", (long)httpResponse.statusCode, responseStr);

        NSData *data = [responseStr dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *state = [NSString stringWithFormat:@"%@", json[@"code"]];

        if ([state isEqualToString:@"200"] || [state isEqualToString:@"0"]) {
            NSDictionary *decryptData = json[@"data"];
            NSLog(@"[HTTP] Decrypt SUCCESS — data: %@", decryptData);

            if (op == BLEPendingTokenHandshake) {
                _tokenHandshakeComplete = YES;
                NSString *info = [NSString stringWithFormat:@"Token handshake complete!\n\nBattery: %@\nUnlocking: %@",
                    decryptData[@"battery"] ?: @"?", decryptData[@"isUnlocking"] ?: @"?"];
                [self showAlert:@"Handshake OK" message:info];
            } else {
                NSString *action = (op == BLEPendingUnlock) ? @"Unlock" : @"Lock";
                NSString *info = [NSString stringWithFormat:@"%@ command sent!\n\nBattery: %@\nUnlocking: %@",
                    action, decryptData[@"battery"] ?: @"?", decryptData[@"isUnlocking"] ?: @"?"];
                [self showAlert:[NSString stringWithFormat:@"%@ Success", action] message:info];
            }
        } else {
            NSString *msg = json[@"message"] ?: json[@"msg"] ?: L(@"checkNetwork");
            NSLog(@"[HTTP] Decrypt failed: code=%@, msg=%@", state, msg);
            [self showAlert:@"Decrypt Failed" message:[NSString stringWithFormat:@"Code: %@\n%@\n\nlockCommand: %@", state, msg, lockCommand]];
        }

        _pendingBLEOperation = BLEPendingNone;
    }] resume];
}

@end
