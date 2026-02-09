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

static NSDictionary *APIEndpoints() {
    return @{
        @"getToken": kUseProduction ?
            @"https://openapi.qiuitoy.com/system/api/device/common/getPlatformApiToken" :
            @"http://192.168.31.163:8115/system/api/device/common/getPlatformApiToken",

        @"addDevice": kUseProduction ?
            @"https://openapi.qiuitoy.com/system/api/platform/device/addDeviceInfo" :
            @"http://192.168.31.163:8115/system/api/platform/device/addDeviceInfo",

        @"queryDevice": kUseProduction ?
            @"https://openapi.qiuitoy.com/system/api/platform/device/queryDeviceInfo" :
            @"http://192.168.31.163:8115/system/api/platform/device/queryDeviceInfo",

        @"getDeviceToken": kUseProduction ?
            @"https://openapi.qiuitoy.com/system/api/device/common/getDeviceToken" :
            @"http://192.168.31.163:8115/system/api/device/common/getDeviceToken",

        @"getUnlockCmd": kUseProduction ?
            @"https://openapi.qiuitoy.com/system/api/device/keyPod/getKeyPodUnlockCmd" :
            @"http://192.168.31.163:8115/system/api/device/keyPod/getKeyPodUnlockCmd",

        @"getLockCmd": kUseProduction ?
            @"https://openapi.qiuitoy.com/system/api/device/keyPod/getKeyPodLockCmd" :
            @"http://192.168.31.163:8115/system/api/device/keyPod/getKeyPodLockCmd"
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

- (void)connectToySynchronize:(NSNotification *)notification {
    NSDictionary *theData = [notification userInfo];
    _bluetoothAddress = theData[@"bluetoothAddress"];
    HKPeripheralInfo *info = theData[@"peripheralInfo"];
    _peripheral = info.peripheral;
    NSLog(@"[BLE] Selected device: %@ (%@)", _peripheral.name, _bluetoothAddress);
}
#pragma mark - BLE Delegate Methods

- (void)connectSuccess {
    _babyMgr.serverUUIDString = @"FFF0";
    _babyMgr.writeUUIDString = @"FFF1";
    _babyMgr.readUUIDString = @"FFF2";
    NSLog(@"[BLE] %@", L(@"connectionSuccess"));
    [self functionUnsend:_deviceToken];
}

- (void)connectFailed {
    NSLog(@"[BLE] %@", L(@"connectionFailed"));
}

- (void)disconnectPeripheral:(CBPeripheral *)peripheral {
    NSLog(@"[BLE] %@: %@", L(@"disconnect"), peripheral.name);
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
            _expiresTime = tokenData[@"expiresTime"];
            NSLog(@"[HTTP] API Token: %@", _platformApiToken);

            UIAlertController *alert = [UIAlertController alertControllerWithTitle:L(@"apiTokenTitle")
                                                                           message:_platformApiToken
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:L(@"ok")
                                                      style:UIAlertActionStyleDefault
                                                    handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        } else {
            NSString *msg = json[@"message"] ?: L(@"checkNetwork");
            NSLog(@"[HTTP] Error: %@", msg);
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
        return;
    }

    if (!_bluetoothAddress || [_bluetoothAddress isEqualToString:@"(null)"]) {
        NSLog(@"[DEBUG] No Bluetooth address.");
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
            _typeId = info[@"typeId"];
            _serialNumber = info[@"serialNumber"];

            NSString *msg = [NSString stringWithFormat:@"createBy:%@ # createTime:%@ # environmentType:%@ # iccid:%@ # serialNumber:%@ # typeId:%@",
                             info[@"createBy"], info[@"createTime"], info[@"environmentType"],
                             info[@"iccid"], _serialNumber, _typeId];

            UIAlertController *alert = [UIAlertController alertControllerWithTitle:L(@"deviceInfoTitle")
                                                                           message:msg
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:L(@"ok") style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        } else {
            NSString *msg = json[@"message"] ?: L(@"checkNetwork");
            NSLog(@"[HTTP] Bind failed: %@", msg);
        }

        [MBProgressHUD hideHUDForView:self.view animated:YES];
    }] resume];
}

- (IBAction)selectorBtn4:(id)sender {
    NSLog(@"[HTTP] Fetching device info...");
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
            _typeId = info[@"typeId"];
            _serialNumber = info[@"serialNumber"];

            NSString *msg = [NSString stringWithFormat:@"createBy:%@ # createTime:%@ # environmentType:%@ # iccid:%@ # serialNumber:%@ # typeId:%@",
                             info[@"createBy"], info[@"createTime"], info[@"environmentType"],
                             info[@"iccid"], _serialNumber, _typeId];

            UIAlertController *alert = [UIAlertController alertControllerWithTitle:L(@"deviceInfoTitle")
                                                                           message:msg
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:L(@"ok") style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        } else {
            NSString *msg = json[@"message"] ?: L(@"checkNetwork");
            NSLog(@"[HTTP] Device info error: %@", msg);
        }

        [MBProgressHUD hideHUDForView:self.view animated:YES];
    }] resume];
}

- (IBAction)selectorBtn5:(id)sender {
    NSLog(@"[HTTP] Getting device token...");
    [MBProgressHUD showHUDAddedTo:self.view animated:YES];

    NSMutableDictionary *params = [NSMutableDictionary dictionary];
    [params setJsonValue:_bluetoothAddress key:@"bluetoothAddress"];
    [params setJsonValue:_serialNumber key:@"serialNumber"];
    [params setJsonValue:_typeId key:@"typeId"];

    NSString *urlStr = @"https://openapi.qiuitoy.com/system/api/device/common/getDeviceToken"; // ✅ Updated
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
        NSLog(@"[HTTP] Device Token Response: %@", responseStr);

        NSData *data = [responseStr dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *state = [NSString stringWithFormat:@"%@", json[@"code"]];

        if ([state isEqualToString:@"200"]) {
            _deviceToken = [NSString stringWithFormat:@"%@", json[@"data"]];
            NSLog(@"[BLE] Will connect to peripheral: %@", _peripheral);

            UIAlertController *alert = [UIAlertController alertControllerWithTitle:L(@"deviceTokenTitle")
                                                                           message:_deviceToken
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:L(@"ok") style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];

            _babyMgr = [HKBabyBluetoothManager sharedManager];
            _babyMgr.delegate = self;
            [_babyMgr connectPeripheral:_peripheral];
        } else {
            NSString *msg = json[@"message"] ?: L(@"getTokenError");
            NSLog(@"[HTTP] Get token error: %@", msg);
        }

        [MBProgressHUD hideHUDForView:self.view animated:YES];
    }] resume];
}
- (IBAction)selectorBtn6:(id)sender {
    NSLog(@"[HTTP] Sending unlock command...");
    [self sendLockCommandWithURL:@"https://openapi.qiuitoy.com/system/api/device/keyPod/getKeyPodUnlockCmd"]; // ✅ Updated
}

- (IBAction)selectorBtn7:(id)sender {
    NSLog(@"[HTTP] Sending lock command...");
    [self sendLockCommandWithURL:@"https://openapi.qiuitoy.com/system/api/device/keyPod/getKeyPodLockCmd"]; // ✅ Updated
}

- (IBAction)selectorBtn8:(id)sender {
    NSLog(@"[BLE] Disconnecting from all devices.");
    [_babyMgr stopScanPeripheral];
    [_babyMgr disconnectAllPeripherals];
}

#pragma mark - Helper Methods

- (void)sendLockCommandWithURL:(NSString *)urlStr {
    [MBProgressHUD showHUDAddedTo:self.view animated:YES];

    NSMutableDictionary *params = [NSMutableDictionary dictionary];
    [params setJsonValue:_bluetoothAddress key:@"bluetoothAddress"];
    [params setJsonValue:_serialNumber key:@"serialNumber"];
    [params setJsonValue:_typeId key:@"typeId"];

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
        NSLog(@"[HTTP] Lock command response: %@", responseStr);

        NSData *data = [responseStr dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *state = [NSString stringWithFormat:@"%@", json[@"code"]];

        if ([state isEqualToString:@"200"]) {
            [self functionUnsend:json[@"data"]];
        } else {
            NSString *msg = json[@"message"] ?: L(@"checkNetwork");
            NSLog(@"[HTTP] Lock/unlock command failed: %@", msg);
        }

        [MBProgressHUD hideHUDForView:self.view animated:YES];
    }] resume];
}
- (void)functionUnsend:(NSString *)message {
    if (!message || message.length == 0) {
        NSLog(@"[BLE] No message to send.");
        return;
    }

    NSData *data = [message dataUsingEncoding:NSUTF8StringEncoding];
    if (!data) {
        NSLog(@"[BLE] Failed to encode message.");
        return;
    }

    [_babyMgr write:data];
;
    NSLog(@"[BLE] Sent message: %@", message);
}


@end
