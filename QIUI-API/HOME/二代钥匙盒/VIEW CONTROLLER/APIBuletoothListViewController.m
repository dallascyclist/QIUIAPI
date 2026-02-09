//
//  APIBuletoothListViewController.m
//  QIUI-API
//
//  Created by mac on 2025/2/13.
//  Refactored by MrWizard 2025/7/23
//

#import "APIBuletoothListViewController.h"
#import "BuletoothListCell.h"
#import "HKBabyBluetoothManager.h"

#pragma mark - Localized Strings

static NSDictionary *LocalizedMessages() {
    return @{
        @"en": @{
            @"viewLoaded": @"[BLE View] Loaded",
            @"startScan": @"[BLE] Started scanning",
            @"stopScan": @"[BLE] Stopped scanning",
            @"bluetoothClosed": @"[BLE] System Bluetooth OFF",
            @"bluetoothOpen": @"[BLE] System Bluetooth ON",
            @"rowSelected": @"[BLE] Row selected, stopping scan",
            @"macExtracted": @"[BLE] Extracted MAC: %@",
            @"peripheralAdded": @"[BLE] Peripheral added to list"
        },
        @"zh-Hans": @{
            @"viewLoaded": @"[蓝牙视图] 已加载",
            @"startScan": @"[蓝牙] 开始扫描",
            @"stopScan": @"[蓝牙] 停止扫描",
            @"bluetoothClosed": @"[蓝牙] 系统蓝牙关闭",
            @"bluetoothOpen": @"[蓝牙] 系统蓝牙开启",
            @"rowSelected": @"[蓝牙] 已选择行，停止扫描",
            @"macExtracted": @"[蓝牙] 提取的MAC地址: %@",
            @"peripheralAdded": @"[蓝牙] 外设已添加至列表"
        }
    };
}

static NSString *L(NSString *key) {
    NSString *lang = [[[NSLocale preferredLanguages] firstObject] lowercaseString];
    NSDictionary *messages = LocalizedMessages()[@"en"]; // Default
    if ([lang hasPrefix:@"zh"]) {
        messages = LocalizedMessages()[@"zh-Hans"];
    }
    return messages[key] ?: key;
}

#pragma mark - Implementation

@interface APIBuletoothListViewController () <UITableViewDataSource, UITableViewDelegate, HKBabyBluetoothManageDelegate>
@property (weak, nonatomic) IBOutlet UITableView *tableView;
@property (strong, nonatomic) HKBabyBluetoothManager *babyMgr;
@property (nonatomic, strong) NSMutableArray *dataSource;
@property (nonatomic, strong) CBPeripheral *peripheral;
@end

@implementation APIBuletoothListViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    NSLog(@"%@", L(@"viewLoaded"));

    _dataSource = [[NSMutableArray alloc] init];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;

    UINib *nib = [UINib nibWithNibName:@"BuletoothListCell" bundle:nil];
    [self.tableView registerNib:nib forCellReuseIdentifier:@"BuletoothListCell"];
    [self.tableView reloadData];

    _babyMgr = [HKBabyBluetoothManager sharedManager];
    _babyMgr.delegate = self;

    NSLog(@"%@", L(@"startScan"));
    [_babyMgr startScanPeripheral];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    NSLog(@"%@", L(@"stopScan"));
    [_babyMgr stopScanPeripheral];
}

#pragma mark - UITableView DataSource / Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.dataSource.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    BuletoothListCell *cell = [tableView dequeueReusableCellWithIdentifier:@"BuletoothListCell"];
    if (!cell) {
        cell = [[[NSBundle mainBundle] loadNibNamed:@"BuletoothListCell" owner:nil options:nil] lastObject];
    }

    NSDictionary *bluetoothInfo = self.dataSource[indexPath.row];
    [cell setBlueData:bluetoothInfo];

    __weak typeof(self) weakSelf = self;
    cell.checkConnectBtnBlock = ^(NSDictionary *bluetoothInfo) {
        [[NSNotificationCenter defaultCenter] postNotificationName:@"connectToySynchronize"
                                                            object:nil
                                                          userInfo:bluetoothInfo];
        [weakSelf.navigationController popViewControllerAnimated:YES];
    };

    return cell;
}


- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 44;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSLog(@"%@", L(@"rowSelected"));
    [_babyMgr stopScanPeripheral];
}

#pragma mark - HKBabyBluetoothManageDelegate

- (void)systemBluetoothClose {
    NSLog(@"%@", L(@"bluetoothClosed"));
}

- (void)sysytemBluetoothOpen {
    NSLog(@"%@", L(@"bluetoothOpen"));
    [_babyMgr startScanPeripheral];
}

- (void)getScanResultPeripherals:(NSArray *)peripheralInfoArr {
    NSDictionary *languageDict = LocalizedMessages();
    NSString *langCode = [[[NSLocale preferredLanguages] firstObject] lowercaseString];
    NSDictionary *msg = languageDict[@"en"];
    if ([langCode hasPrefix:@"zh"]) {
        msg = languageDict[@"zh-Hans"];
    }

    NSLog(@"[BLE] %@", msg[@"scanningDevices"]);

    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.dataSource.count > 0) {
            [self.dataSource removeAllObjects];
        }

        for (HKPeripheralInfo *info in peripheralInfoArr) {
            NSData *data = info.advertisementData[@"kCBAdvDataManufacturerData"];
            if (!data || data.length < 8) {
                NSLog(@"[BLE] %@", msg[@"noManufacturerData"]);
                continue;
            }

            NSUInteger len = data.length;
            Byte *byteData = (Byte *)malloc(len);
            memcpy(byteData, [data bytes], len);

            NSMutableArray *bytesAry = [[NSMutableArray alloc] init];
            for (int i = 0; i < len; i++) {
                NSString *hexString = [NSString stringWithFormat:@"%02x", byteData[i]];
                if (_typeId == 4 || _typeId == 9) {
                    if (i >= 3 && i <= 8) [bytesAry addObject:hexString];
                } else if (_typeId == 6) {
                    if (i >= 0 && i <= 5) [bytesAry addObject:hexString];
                } else {
                    if (i >= 2 && i <= 7) [bytesAry addObject:hexString];
                }
            }

            free(byteData);

            if (bytesAry.count >= 6) {
                NSString *macAddr = @"";
                if (_typeId == 4 || _typeId == 9) {
                    macAddr = [NSString stringWithFormat:@"%@:%@:%@:%@:%@:%@",
                               bytesAry[5], bytesAry[4], bytesAry[3],
                               bytesAry[2], bytesAry[1], bytesAry[0]];
                } else {
                    macAddr = [NSString stringWithFormat:@"%@:%@:%@:%@:%@:%@",
                               bytesAry[0], bytesAry[1], bytesAry[2],
                               bytesAry[3], bytesAry[4], bytesAry[5]];
                }

                NSLog(@"[BLE] %@: %@", msg[@"foundPeripheral"], macAddr);

                NSMutableDictionary *dic = [[NSMutableDictionary alloc] init];
                dic[@"bluetoothAddress"] = macAddr;
                dic[@"peripheralInfo"] = info;
                [self.dataSource addObject:dic];
            } else {
                NSLog(@"[BLE] %@", msg[@"invalidMACData"]);
            }
        }

        NSLog(@"[BLE] %@", msg[@"reloadingTable"]);
        [self.tableView reloadData];
    });
}


- (void)requestNetwork:(NSString *)macAddr info:(HKPeripheralInfo *)info {
    NSMutableDictionary *dic = [NSMutableDictionary dictionary];
    dic[@"bluetoothAddress"] = macAddr;
    dic[@"peripheralInfo"] = info;

    [self.dataSource addObject:dic];
    [self.tableView reloadData];
    NSLog(@"%@", L(@"peripheralAdded"));
}

@end
