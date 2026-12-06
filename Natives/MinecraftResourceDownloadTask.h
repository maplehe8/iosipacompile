#import <UIKit/UIKit.h>

@class ModpackAPI;

FOUNDATION_EXPORT NSString *const DownloadDisplayNameKey;

@interface MinecraftResourceDownloadTask : NSObject
@property NSProgress *progress, *textProgress;
- (NSArray<NSProgress *> *)downloadRowsIfCountChanged:(NSUInteger)count;
@property NSMutableDictionary* metadata;
@property(nonatomic, copy) void(^handleError)(void);

- (NSURLSessionDownloadTask *)createDownloadTask:(NSString *)url size:(NSUInteger)size sha:(NSString *)sha altName:(NSString *)altName toPath:(NSString *)path;
- (void)finishDownloadWithErrorString:(NSString *)error;

- (void)downloadVersion:(NSDictionary *)version;
- (void)downloadModpackFromAPI:(ModpackAPI *)api detail:(NSDictionary *)modDetail atIndex:(NSUInteger)selectedVersion;

@end
