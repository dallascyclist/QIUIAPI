//
//  HKBabyBluetoothManager.m
//  HKBabyBluetooth
//
//  Created by 刘华坤 on 2019/3/15.
//  Refactored by MrWizard 2025/7/23
//

#import "HKBabyBluetoothManager.h"
#import "QIUILocalization.h"

@interface HKBabyBluetoothManager ()

@property (nonatomic, strong) BabyBluetooth    *babyBluetooth;
@property (nonatomic, strong) NSMutableArray   *peripheralArr;
@property (nonatomic, strong) CBCharacteristic *writeCharacteristic;
@property (nonatomic, strong) CBCharacteristic *readCharacteristic;
@property (nonatomic, strong) CBPeripheral     *currentPeripheral;

@end

@implementation HKBabyBluetoothManager

- (NSMutableArray *)peripheralArr {
    if (!_peripheralArr) {
        _peripheralArr = [NSMutableArray new];
    }
    return _peripheralArr;
}

+ (HKBabyBluetoothManager *)sharedManager {
    static HKBabyBluetoothManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[HKBabyBluetoothManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [self initBabyBluetooth];
    }
    return self;
}

- (void)initBabyBluetooth {
    self.babyBluetooth = [BabyBluetooth shareBabyBluetooth];
    [self babyBluetoothDelegate];
}

#pragma mark - BLE Delegate Setup

- (void)babyBluetoothDelegate {
    __weak typeof(self) weakSelf = self;

    [self.babyBluetooth setBlockOnCentralManagerDidUpdateState:^(CBCentralManager *central) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([weakSelf respondsToSelector:@selector(systemBluetoothState:)]) {
                [weakSelf systemBluetoothState:central.state];
            }
        });
    }];

    [self.babyBluetooth setFilterOnDiscoverPeripherals:^BOOL(NSString *peripheralName, NSDictionary *advertisementData, NSNumber *RSSI) {
        if ([peripheralName hasPrefix:kMyDevilPrefix] || [peripheralName hasPrefix:kMyDevilsPrefix] || [peripheralName hasPrefix:kMyDevilsOKUPrefix] || [peripheralName hasPrefix:kMyTAILSSPPrefix]) {
            return YES;
        }

        NSArray *uuids = [advertisementData objectForKey:@"kCBAdvDataServiceUUIDs"];
        for (CBUUID *uuid in uuids) {
            if ([uuid isEqual:[CBUUID UUIDWithString:kMyDevicePrefix]] ||
                [uuid isEqual:[CBUUID UUIDWithString:kMyDevilsKeyPrefix]] ||
                [uuid isEqual:[CBUUID UUIDWithString:kMyDevilsSPPrefix]] ||
                [uuid isEqual:[CBUUID UUIDWithString:kMyTAILSSPPrefix]]) {
                return YES;
            }
        }
        return NO;
    }];

    [self.babyBluetooth setBlockOnDiscoverToPeripherals:^(CBCentralManager *central, CBPeripheral *peripheral, NSDictionary *advertisementData, NSNumber *RSSI) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([weakSelf respondsToSelector:@selector(scanResultPeripheral:advertisementData:rssi:)]) {
                [weakSelf scanResultPeripheral:peripheral advertisementData:advertisementData rssi:RSSI];
            }
        });
    }];

    BabyRhythm *rhythm = [[BabyRhythm alloc] init];

    [self.babyBluetooth setBlockOnConnectedAtChannel:channelOnPeropheralView block:^(CBCentralManager *central, CBPeripheral *peripheral) {
        NSLog(@"%@", L(@"ble.connectSuccess"));
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([weakSelf respondsToSelector:@selector(connectSuccess)]) {
                [weakSelf connectSuccess];
            }
        });
    }];

    [self.babyBluetooth setBlockOnFailToConnectAtChannel:channelOnPeropheralView block:^(CBCentralManager *central, CBPeripheral *peripheral, NSError *error) {
        NSLog(@"%@", L(@"ble.connectFail"));
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([weakSelf respondsToSelector:@selector(connectFailed)]) {
                [weakSelf connectFailed];
            }
        });
    }];

    [self.babyBluetooth setBlockOnDisconnectAtChannel:channelOnPeropheralView block:^(CBCentralManager *central, CBPeripheral *peripheral, NSError *error) {
        NSLog([NSString stringWithFormat:L(@"ble.disconnect"), peripheral.name ?: @"<unknown>"]);
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([weakSelf respondsToSelector:@selector(disconnectPeripheral:)]) {
                [weakSelf disconnectPeripheral:peripheral];
            }
        });
    }];

    [self.babyBluetooth setBlockOnDiscoverCharacteristicsAtChannel:channelOnPeropheralView block:^(CBPeripheral *peripheral, CBService *service, NSError *error) {
        NSString *serviceUUID = [NSString stringWithFormat:@"%@", service.UUID];
        if ([serviceUUID isEqualToString:weakSelf.serverUUIDString]) {
            for (CBCharacteristic *ch in service.characteristics) {
                NSString *chUUID = [NSString stringWithFormat:@"%@", ch.UUID];

                if (ch.properties & 0xC) {
                    if (weakSelf.isTAILS && [chUUID isEqualToString:weakSelf.writeUUIDString]) {
                        weakSelf.writeCharacteristic = ch;
                    } else if (!weakSelf.isTAILS) {
                        weakSelf.writeCharacteristic = ch;
                    }
                }

                if (ch.properties & 0x10) {
                    weakSelf.readCharacteristic = ch;
                    [weakSelf.currentPeripheral setNotifyValue:YES forCharacteristic:ch];
                }
            }
        }
    }];

    [self.babyBluetooth setBlockOnReadValueForCharacteristicAtChannel:channelOnPeropheralView block:^(CBPeripheral *peripheral, CBCharacteristic *characteristic, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([weakSelf respondsToSelector:@selector(readData:)]) {
                [weakSelf readData:characteristic.value];
            }
        });
    }];
}

#pragma mark - BLE Operation Methods

- (void)systemBluetoothState:(CBManagerState)state API_AVAILABLE(ios(10.0)) {
    if (state == CBManagerStatePoweredOn) {
        if ([self.delegate respondsToSelector:@selector(sysytemBluetoothOpen)]) {
            [self.delegate sysytemBluetoothOpen];
        }
    } else if (state == CBManagerStatePoweredOff) {
        if ([self.delegate respondsToSelector:@selector(systemBluetoothClose)]) {
            [self.delegate systemBluetoothClose];
        }
    }
}

- (void)startScanPeripheral {
    NSLog(@"%@", L(@"ble.scanStarted"));
    self.babyBluetooth.scanForPeripherals().begin();
    
}

- (void)stopScanPeripheral {
    NSLog(@"%@", L(@"ble.scanStopped"));
    [self.peripheralArr removeAllObjects];
    [self.babyBluetooth cancelScan];
}

- (void)scanResultPeripheral:(CBPeripheral *)peripheral advertisementData:(NSDictionary *)advertisementData rssi:(NSNumber *)RSSI {
    for (HKPeripheralInfo *info in self.peripheralArr) {
        if ([info.peripheral.identifier isEqual:peripheral.identifier]) return;
    }

    HKPeripheralInfo *info = [[HKPeripheralInfo alloc] init];
    info.peripheral = peripheral;
    info.advertisementData = advertisementData;
    info.RSSI = RSSI;
    [self.peripheralArr addObject:info];

    NSLog(L(@"ble.deviceDiscovered"), peripheral.name ?: @"<unknown>", RSSI);

    if ([self.delegate respondsToSelector:@selector(getScanResultPeripherals:)]) {
        [self.delegate getScanResultPeripherals:self.peripheralArr];
    }
}

- (void)connectPeripheral:(CBPeripheral *)peripheral {
    NSLog(@"[BLE] Attempting to connect to peripheral: %@", peripheral.name ?: @"<unnamed>");
    [self.babyBluetooth cancelAllPeripheralsConnection];
    self.currentPeripheral = peripheral;

    self.babyBluetooth.having(peripheral).and.channel(channelOnPeropheralView)
        .then.connectToPeripherals()
        .discoverServices()
        .discoverCharacteristics()
        .readValueForCharacteristic()
        .discoverDescriptorsForCharacteristic()
        .readValueForDescriptors()
        .begin();
}

- (void)connectSuccess {
    NSLog(@"[BLE] connectSuccess delegate fired");
    if ([self.delegate respondsToSelector:@selector(connectSuccess)]) {
        [self.delegate connectSuccess];
    }
}

- (void)connectFailed {
    NSLog(@"[BLE] connectFailed delegate fired");
    if ([self.delegate respondsToSelector:@selector(connectFailed)]) {
        [self.delegate connectFailed];
    }
}

- (void)disconnectPeripheral:(CBPeripheral *)peripheral {
    if ([self.delegate respondsToSelector:@selector(disconnectPeripheral:)]) {
        [self.delegate disconnectPeripheral:peripheral];
    }
}

- (NSArray *)getCurrentPeripherals {
    return [self.babyBluetooth findConnectedPeripherals];
}

- (void)searchServerAndCharacteristicUUID {
    self.babyBluetooth.having(self.currentPeripheral).and.channel(channelOnPeropheralView)
        .then.connectToPeripherals()
        .discoverServices()
        .discoverCharacteristics()
        .readValueForCharacteristic()
        .discoverDescriptorsForCharacteristic()
        .readValueForDescriptors()
        .begin();
}

- (void)disconnectAllPeripherals {
    [self.babyBluetooth cancelAllPeripheralsConnection];
}

- (void)disconnectLastPeripheral:(CBPeripheral *)peripheral {
    [self.babyBluetooth cancelPeripheralConnection:peripheral];
}

- (void)write:(NSData *)msgData {
    if (!self.writeCharacteristic) {
        NSLog(@"%@", L(@"ble.writeFail"));
        [[NSNotificationCenter defaultCenter] postNotificationName:@"refishWriteUUIDString" object:nil];
        return;
    }

    [self.currentPeripheral writeValue:msgData forCharacteristic:self.writeCharacteristic type:CBCharacteristicWriteWithoutResponse];
    NSLog(@"%@", L(@"ble.writeSent"));
}

- (void)readData:(NSData *)valueData {
    NSString *hexString = [valueData description];
    NSLog(L(@"ble.readValue"), hexString);
    if ([self.delegate respondsToSelector:@selector(readData:)]) {
        [self.delegate readData:valueData];
    }
}

@end
