//
//  QIUILocalization.h
//  QIUI-API
//
//  Created by MrWizard on 2026/2/8.
//

#import <Foundation/Foundation.h>

@interface QIUILocalization : NSObject

+ (instancetype)shared;

/// Detected language code: @"en", @"zh-Hans"
@property (nonatomic, copy, readonly) NSString *languageCode;

/// Returns localized string for key. Fallback: detected → zh-Hans → raw key.
- (NSString *)localizedString:(NSString *)key;

@end

/// Convenience macro — drop-in replacement for per-file L() functions.
#define L(key) [[QIUILocalization shared] localizedString:(key)]
