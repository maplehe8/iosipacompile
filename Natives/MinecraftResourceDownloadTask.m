#include <CommonCrypto/CommonDigest.h>

#import "authenticator/BaseAuthenticator.h"
#import "installer/modpack/ModpackAPI.h"
#import "AFNetworking.h"
#import "LauncherNavigationController.h"
#import "LauncherPreferences.h"
#import "MinecraftResourceDownloadTask.h"
#import "MinecraftResourceUtils.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

NSString *const DownloadDisplayNameKey = @"AmethystDownloadDisplayName";

@interface MinecraftResourceDownloadTask ()
@property AFURLSessionManager* manager;
@property NSMutableArray<NSProgress *> *downloadRows;
@property NSString *modpackArchivePath;
@end

@implementation MinecraftResourceDownloadTask

- (instancetype)init {
    self = [super init];
    // TODO: implement background download
    NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration defaultSessionConfiguration];
    configuration.timeoutIntervalForRequest = 86400;
    //backgroundSessionConfigurationWithIdentifier:@"net.kdt.pojavlauncher.downloadtask"];
    self.manager = [[AFURLSessionManager alloc] initWithSessionConfiguration:configuration];
    self.downloadRows = [NSMutableArray new];
    return self;
}

// Add file to the queue
- (NSURLSessionDownloadTask *)createDownloadTask:(NSString *)url size:(NSUInteger)size sha:(NSString *)sha altName:(NSString *)altName toPath:(NSString *)path success:(void (^)())success {
    BOOL fileExists = [NSFileManager.defaultManager fileExistsAtPath:path];
    // logSuccess?
    if (fileExists && [self checkSHA:sha forFile:path altName:altName]) {
        if (success) success();
        return nil;
    } else if (![self checkAccessWithDialog:YES]) {
        return nil;
    }

    NSString *name = altName ?: path.lastPathComponent;
    NSURL *source = [url isKindOfClass:NSString.class] ? [NSURL URLWithString:url] : nil;
    if (!source.host.length || (![source.scheme.lowercaseString isEqualToString:@"https"] && ![source.scheme.lowercaseString isEqualToString:@"http"])) {
        [self finishDownloadWithErrorString:[NSString stringWithFormat:@"Missing or invalid download URL for %@.", name]];
        return nil;
    }
    NSURLRequest *request = [NSURLRequest requestWithURL:source];
    __block NSProgress *progress;
    NSURLSessionDownloadTask *task = [self.manager downloadTaskWithRequest:request progress:nil
    destination:^NSURL * _Nonnull(NSURL * _Nonnull targetPath, NSURLResponse * _Nonnull response) {
        NSLog(@"[MCDL] Downloading %@", name);
        [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
        [NSFileManager.defaultManager removeItemAtPath:path error:nil];
        return [NSURL fileURLWithPath:path];
    } completionHandler:^(NSURLResponse * _Nonnull response, NSURL * _Nullable filePath, NSError * _Nullable error) {
        if (self.progress.cancelled) {
            // Ignore any further errors
        } else if (error != nil) {
            [self finishDownloadWithError:error file:name];
        } else if (![self checkSHA:sha forFile:path altName:altName]) {
            [self finishDownloadWithErrorString:[NSString stringWithFormat:@"Failed to verify file %@: SHA1 mismatch", path.lastPathComponent]];
        } else {
            [self finishFileProgress:progress];
            if (success) success();
            // NSURLSession can report all bytes received before the file is moved and verified.
            self.progress.completedUnitCount += 1;
        }
    }];

    if (task) {
        progress = [self.manager downloadProgressForTask:task];
        [self addDownloadProgress:progress size:size name:name];
    }

    return task;
}

- (NSURLSessionDownloadTask *)createDownloadTask:(NSString *)url size:(NSUInteger)size sha:(NSString *)sha altName:(NSString *)altName toPath:(NSString *)path {
    return [self createDownloadTask:url size:size sha:sha altName:altName toPath:path success:nil];
}

- (void)finishFileProgress:(NSProgress *)progress {
    // Foundation leaves 0/0 unfinished. Give a verified empty file one completed unit.
    int64_t units = MAX((int64_t)1, progress.completedUnitCount);
    progress.totalUnitCount = units;
    progress.completedUnitCount = units;
}

- (NSArray<NSProgress *> *)downloadRowsIfCountChanged:(NSUInteger)count {
    @synchronized (self.downloadRows) {
        return count == self.downloadRows.count ? nil : [self.downloadRows copy];
    }
}

- (void)addDownloadProgress:(NSProgress *)progress size:(NSUInteger)size name:(NSString *)name {
    NSUInteger fileSize = size>0 ? size : 1;
    progress.kind = NSProgressKindFile;
    if (size > 0) {
        progress.totalUnitCount = fileSize;
    }
    [progress setUserInfoObject:name forKey:DownloadDisplayNameKey];
    @synchronized (self.downloadRows) {
        [self.downloadRows addObject:progress];
    }
    self.progress.totalUnitCount += fileSize + 1;
    [self.progress addChild:progress withPendingUnitCount:fileSize];
    self.textProgress.totalUnitCount = self.progress.totalUnitCount;
}

- (void)fetchManifestVersion:(NSString *)versionId success:(void (^)(NSDictionary *))success {
    AFHTTPSessionManager *manager = AFHTTPSessionManager.manager;
    [manager GET:@"https://piston-meta.mojang.com/mc/game/version_manifest_v2.json" parameters:nil headers:nil progress:nil success:^(NSURLSessionDataTask *task, NSDictionary *manifest) {
        NSString *resolved = versionId;
        if ([versionId isEqualToString:@"latest-release"] || [versionId isEqualToString:@"latest-snapshot"]) {
            resolved = manifest[@"latest"][[versionId substringFromIndex:@"latest-".length]];
        }
        NSDictionary *entry = (id)[MinecraftResourceUtils findVersion:resolved inList:manifest[@"versions"]];
        if ([entry[@"url"] length]) {
            success(entry);
        } else {
            [self finishDownloadWithErrorString:[NSString stringWithFormat:@"No download is listed for Minecraft %@.", versionId]];
        }
    } failure:^(NSURLSessionDataTask *task, NSError *error) {
        [self finishDownloadWithError:error file:@"version_manifest_v2.json"];
    }];
}

- (void)downloadVersionMetadata:(NSDictionary *)version success:(void (^)())success {
    // Download base json
    NSString *versionStr = version[@"id"];
    if ([versionStr isEqualToString:@"latest-release"]) {
        versionStr = getPrefObject(@"internal.latest_version.release") ?: versionStr;
    } else if ([versionStr isEqualToString:@"latest-snapshot"]) {
        versionStr = getPrefObject(@"internal.latest_version.snapshot") ?: versionStr;
    }

    if ([versionStr isEqualToString:@"latest-release"] || [versionStr isEqualToString:@"latest-snapshot"]) {
        [self fetchManifestVersion:versionStr success:^(NSDictionary *entry) {
            [self downloadVersionMetadata:entry success:success];
        }];
        return;
    }
    NSString *profilePath = [NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json", getenv("POJAV_GAME_DIR"), versionStr];
    NSString *path = profilePath;
    void (^completionBlock)(void) = ^{
        self.metadata = parseJSONFromFile(profilePath);
        if (self.metadata[@"NSErrorObject"]) {
            [self finishDownloadWithErrorString:[self.metadata[@"NSErrorObject"] localizedDescription]];
            return;
        }
        if (self.metadata[@"inheritsFrom"]) {
            NSMutableDictionary *parent = parseJSONFromFile([NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json", getenv("POJAV_GAME_DIR"), self.metadata[@"inheritsFrom"]]);
            if (parent[@"NSErrorObject"]) {
                [self finishDownloadWithErrorString:[parent[@"NSErrorObject"] localizedDescription]];
                return;
            }
            [MinecraftResourceUtils processVersion:self.metadata inheritsFrom:parent];
            self.metadata = parent;
        }
        [MinecraftResourceUtils tweakVersionJson:self.metadata];
        success();
    };

    NSDictionary *remote = version[@"url"] ? version : (id)[MinecraftResourceUtils findVersion:versionStr inList:remoteVersionList];
    if (!remote && [NSFileManager.defaultManager fileExistsAtPath:path]) {
        NSDictionary *local = parseJSONFromFile(path);
        if (!local[@"inheritsFrom"]) {
            completionBlock();
            return;
        }
        // Keep the child path for completionBlock. Only fetch the missing parent.
        versionStr = local[@"inheritsFrom"];
        path = [NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json", getenv("POJAV_GAME_DIR"), versionStr];
        remote = (id)[MinecraftResourceUtils findVersion:versionStr inList:remoteVersionList];
        if (!remote && [NSFileManager.defaultManager fileExistsAtPath:path]) {
            completionBlock();
            return;
        }
    }

    void (^downloadMetadata)(NSDictionary *) = ^(NSDictionary *entry) {
        NSString *url = entry[@"url"];
        NSString *sha = entry[@"sha1"] ?: url.stringByDeletingLastPathComponent.lastPathComponent;
        NSURLSessionDownloadTask *task = [self createDownloadTask:url size:[entry[@"size"] unsignedLongLongValue] sha:sha altName:nil toPath:path success:completionBlock];
        [task resume];
    };
    if (remote[@"url"]) {
        downloadMetadata(remote);
        return;
    }

    // The launcher can be used offline or after its initial manifest request failed.
    // Resolve this version on demand before asking NSURLSession to download its metadata.
    [self fetchManifestVersion:versionStr success:downloadMetadata];
}

#pragma mark - Minecraft installation

// Validate the cached or newly downloaded index before it can drive scheduling.
static NSDictionary *readAssetIndex(NSString *path) {
    NSDictionary *index = parseJSONFromFile(path);
    if (![index isKindOfClass:NSDictionary.class] || ![index[@"objects"] isKindOfClass:NSDictionary.class]) return nil;
    for (NSString *flag in @[@"virtual", @"map_to_resources"]) {
        if (index[flag] && ![index[flag] isKindOfClass:NSNumber.class]) return nil;
    }
    NSCharacterSet *nonHex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"].invertedSet;
    for (NSString *name in index[@"objects"]) {
        NSDictionary *entry = index[@"objects"][name];
        if (!name.length || name.isAbsolutePath || [name.pathComponents containsObject:@".."] ||
            ![entry isKindOfClass:NSDictionary.class]) return nil;
        NSString *hash = entry[@"hash"];
        if (![hash isKindOfClass:NSString.class] || hash.length != 40 || [hash rangeOfCharacterFromSet:nonHex].location != NSNotFound) return nil;
        NSNumber *size = entry[@"size"];
        if (size && (![size isKindOfClass:NSNumber.class] || size.longLongValue < 0)) return nil;
    }
    return index;
}

- (void)downloadAssetMetadataWithSuccess:(void (^)())success {
    NSDictionary *assetIndex = self.metadata[@"assetIndex"];
    if (!assetIndex) {
        success();
        return;
    }
    NSString *indexID = [assetIndex isKindOfClass:NSDictionary.class] ? assetIndex[@"id"] : nil;
    if (![indexID isKindOfClass:NSString.class] || !indexID.length || ![indexID isEqual:indexID.lastPathComponent] ||
        [indexID isEqual:@"."] || [indexID isEqual:@".."]) {
        [self finishDownloadWithErrorString:@"Missing or invalid asset index name."];
        return;
    }
    NSString *name = [NSString stringWithFormat:@"assets/indexes/%@.json", indexID];
    NSString *path = [@(getenv("POJAV_GAME_DIR")) stringByAppendingPathComponent:name];
    NSString *url = assetIndex[@"url"];
    NSString *sha = [assetIndex[@"sha1"] isKindOfClass:NSString.class] ? assetIndex[@"sha1"] : nil;
    if (!sha.length && [url isKindOfClass:NSString.class]) {
        NSString *directory = url.stringByDeletingLastPathComponent.lastPathComponent;
        NSCharacterSet *nonHex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"].invertedSet;
        if (directory.length == 40 && [directory rangeOfCharacterFromSet:nonHex].location == NSNotFound) sha = directory;
    }
    NSNumber *reportedSize = assetIndex[@"size"];
    NSUInteger size = [reportedSize isKindOfClass:NSNumber.class] && reportedSize.longLongValue > 0 ? reportedSize.unsignedLongLongValue : 0;
    NSFileManager *fm = NSFileManager.defaultManager;
    if ([fm fileExistsAtPath:path] && [self checkSHA:sha forFile:path altName:name]) {
        NSDictionary *cached = readAssetIndex(path);
        if (cached) {
            self.metadata[@"assetIndexObj"] = cached;
            success();
            return;
        }
        NSError *error = nil;
        if (![fm removeItemAtPath:path error:&error]) {
            [self finishDownloadWithError:error file:name];
            return;
        }
    }
    NSURLSessionDownloadTask *task = [self createDownloadTask:url size:size sha:sha altName:name toPath:path success:^{
        NSDictionary *index = readAssetIndex(path);
        if (!index) {
            [fm removeItemAtPath:path error:nil];
            [self finishDownloadWithErrorString:[NSString stringWithFormat:@"Invalid asset index: %@", name]];
            return;
        }
        self.metadata[@"assetIndexObj"] = index;
        success();
    }];
    [task resume];
}

- (NSArray *)downloadClientLibraries {
    NSMutableArray *tasks = [NSMutableArray new];
    for (NSDictionary *library in self.metadata[@"libraries"]) {
        NSString *name = library[@"name"];

        if ([library[@"skip"] boolValue]) continue;
        NSDictionary *artifact = library[@"downloads"][@"artifact"];
        if (!artifact) {
            NSArray *parts = [name componentsSeparatedByString:@":"];
            if (parts.count < 3) {
                [self finishDownloadWithErrorString:[NSString stringWithFormat:@"Missing library coordinates for %@.", name]];
                return nil;
            }
            NSString *prefix = [library[@"url"] stringByReplacingOccurrencesOfString:@"http://" withString:@"https://"] ?: @"https://libraries.minecraft.net/";
            NSString *relativePath = [NSString stringWithFormat:@"%1$@/%2$@/%3$@/%2$@-%3$@.jar", [parts[0] stringByReplacingOccurrencesOfString:@"." withString:@"/"], parts[1], parts[2]];
            NSString *separator = [prefix hasSuffix:@"/"] ? @"" : @"/";
            artifact = @{
                @"path": relativePath,
                @"url": [NSString stringWithFormat:@"%@%@%@", prefix, separator, relativePath],
                @"sha1": library[@"sha1"] ?: [library[@"checksums"] firstObject] ?: @"",
                @"size": library[@"size"] ?: @0
            };
        }
        NSString *path = [NSString stringWithFormat:@"%s/libraries/%@", getenv("POJAV_GAME_DIR"), artifact[@"path"]];
        NSString *sha = artifact[@"sha1"];
        NSUInteger size = [artifact[@"size"] unsignedLongLongValue];
        NSString *url = artifact[@"url"];

        NSURLSessionDownloadTask *task = [self createDownloadTask:url size:size sha:sha altName:name toPath:path success:nil];
        if (task) {
            [tasks addObject:task];
        } else if (self.progress.cancelled) {
            return nil;
        }
    }
    return tasks;
}

- (NSArray *)downloadClientAssets {
    NSMutableArray *tasks = [NSMutableArray new];
    NSDictionary *assets = self.metadata[@"assetIndexObj"];
    if (!assets) {
        return @[];
    }
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *assetsRoot = [NSString stringWithFormat:@"%s/assets", getenv("POJAV_GAME_DIR")];
    NSString *virtualRoot;
    if ([assets[@"virtual"] boolValue]) {
        NSString *indexID = self.metadata[@"assetIndex"][@"id"];
        if (!indexID.length || ![indexID isEqualToString:indexID.lastPathComponent] ||
            [indexID isEqualToString:@"."] || [indexID isEqualToString:@".."]) {
            [self finishDownloadWithErrorString:@"Invalid virtual asset index name"];
            return nil;
        }
        virtualRoot = [[assetsRoot stringByAppendingPathComponent:@"virtual"] stringByAppendingPathComponent:indexID];
    }
    BOOL namedPaths = virtualRoot != nil || [assets[@"map_to_resources"] boolValue];
    NSMutableSet *objectHashes = namedPaths ? nil : [NSMutableSet new];
    for (NSString *name in assets[@"objects"]) {
        NSDictionary *object = assets[@"objects"][name];
        NSString *hash = [object[@"hash"] lowercaseString];
        NSString *pathname = [NSString stringWithFormat:@"%@/%@", [hash substringToIndex:2], hash];
        NSUInteger size = [object[@"size"] unsignedLongLongValue];

        NSString *path;
        if ([assets[@"map_to_resources"] boolValue]) {
            path = [NSString stringWithFormat:@"%s/resources/%@", getenv("POJAV_GAME_DIR"), name];
        } else {
            path = [NSString stringWithFormat:@"%s/assets/objects/%@", getenv("POJAV_GAME_DIR"), pathname];
        }

        /* Special case for 1.19+
         * Since 1.19-pre1, setting the window icon on macOS invokes ObjC.
         * However, if an IOException occurs, it won't try to set.
         * We skip downloading the icon file to workaround this. */
        if ([name hasSuffix:@"/minecraft.icns"]) {
            [NSFileManager.defaultManager removeItemAtPath:path error:nil];
            continue;
        }

        // Several sound names can point to one physical file in the object store.
        // Virtual assets and mapped resources each need their own named file.
        if ([objectHashes containsObject:hash]) continue;
        [objectHashes addObject:hash];
        if (virtualRoot) {
            NSString *cachePath = path;
            path = [virtualRoot stringByAppendingPathComponent:name];
            // Reuse objects left by earlier versions, including on offline launches.
            if (![fm fileExistsAtPath:path] && [fm fileExistsAtPath:cachePath] &&
                [self checkSHA:hash forFile:cachePath altName:name]) {
                NSError *error = nil;
                if (![fm createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES
                                     attributes:nil error:&error] ||
                    ![fm copyItemAtPath:cachePath toPath:path error:&error]) {
                    [self finishDownloadWithError:error file:name];
                    return nil;
                }
            }
        }
        NSString *url = [NSString stringWithFormat:@"https://resources.download.minecraft.net/%@", pathname];
        NSURLSessionDownloadTask *task = [self createDownloadTask:url size:size sha:hash altName:name toPath:path success:nil];
        if (task) {
            [tasks addObject:task];
        } else if (self.progress.cancelled) {
            return nil;
        }
    }
    return tasks;
}

- (void)downloadVersion:(NSDictionary *)version {
    [self prepareForDownload];
    [self downloadVersionMetadata:version success:^{
        [self downloadAssetMetadataWithSuccess:^{
            NSArray *libTasks = [self downloadClientLibraries];
            if (!libTasks || self.progress.cancelled) return;
            NSArray *assetTasks = [self downloadClientAssets];
            if (!assetTasks || self.progress.cancelled) return;
            // Drop the 1 byte we set initially
            self.progress.totalUnitCount--;
            self.textProgress.totalUnitCount--;
            if (self.progress.totalUnitCount == 0) {
                // We have nothing to download, invoke completion observer
                self.progress.totalUnitCount = 1;
                self.progress.completedUnitCount = 1;
                self.textProgress.totalUnitCount = 1;
                self.textProgress.completedUnitCount = 1;
                return;
            }
            [libTasks makeObjectsPerformSelector:@selector(resume)];
            [assetTasks makeObjectsPerformSelector:@selector(resume)];
            [self.metadata removeObjectForKey:@"assetIndexObj"];
        }];
    }];
}

#pragma mark - Modpack installation

- (void)downloadModpackFromAPI:(ModpackAPI *)api detail:(NSDictionary *)modDetail atIndex:(NSUInteger)selectedVersion {
    [self prepareForDownload];

    NSArray *urls = modDetail[@"versionUrls"], *sizes = modDetail[@"versionSizes"], *hashes = modDetail[@"versionHashes"];
    if (selectedVersion >= urls.count || selectedVersion >= sizes.count || selectedVersion >= hashes.count) {
        [self finishDownloadWithErrorString:@"The selected modpack version is no longer available."];
        return;
    }
    NSString *url = urls[selectedVersion];
    NSNumber *reportedSize = sizes[selectedVersion];
    NSUInteger size = [reportedSize isKindOfClass:NSNumber.class] && reportedSize.longLongValue > 0 ? reportedSize.unsignedLongLongValue : 0;
    NSString *sha = [hashes[selectedVersion] isKindOfClass:NSString.class] ? hashes[selectedVersion] : nil;
    NSString *name = [[modDetail[@"title"] lowercaseString] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    name = [name stringByReplacingOccurrencesOfString:@" " withString:@"_"];
    // An earlier attempt or a different version of this pack may have left a file behind.
    NSString *packagePath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"zip"]];

    self.modpackArchivePath = packagePath;
    NSURLSessionDownloadTask *task = [self createDownloadTask:url size:size sha:sha altName:nil toPath:packagePath success:^{
        NSString *path = [NSString stringWithFormat:@"%s/custom_gamedir/%@", getenv("POJAV_GAME_DIR"), name];
        [api downloader:self submitDownloadTasksFromPackage:packagePath toPath:path];
        [self cleanModpackArchive];
    }];
    [task resume];
}

#pragma mark - Utilities

- (void)prepareForDownload {
    // Create a fake progress which is used to update completedUnitCount properly
    // (completedUnitCount does not update unless subprogress completes)
    self.textProgress = [NSProgress new];
    self.textProgress.kind = NSProgressKindFile;
    self.textProgress.fileOperationKind = NSProgressFileOperationKindDownloading;
    self.textProgress.totalUnitCount = -1;

    self.progress = [NSProgress new];
    // Push 1 byte so it won't accidentally finish after downloading assets index
    self.progress.totalUnitCount = 1;
    @synchronized (self.downloadRows) {
        [self.downloadRows removeAllObjects];
    }
}

- (void)cleanModpackArchive {
    NSString *path = self.modpackArchivePath;
    if (path) {
        [NSFileManager.defaultManager removeItemAtPath:path error:nil];
        self.modpackArchivePath = nil;
    }
}

- (void)finishDownloadWithErrorString:(NSString *)error {
    [self.progress cancel];
    [self cleanModpackArchive];
    [self.manager invalidateSessionCancelingTasks:YES resetSession:YES];
    showDialog(localize(@"Error", nil), error);
    self.handleError();
}

- (void)finishDownloadWithError:(NSError *)error file:(NSString *)file {
    NSString *errorStr = [NSString stringWithFormat:localize(@"launcher.mcl.error_download", NULL), file, error.localizedDescription];
    NSLog(@"[MCDL] Error: %@ %@", errorStr, NSThread.callStackSymbols);
    [self finishDownloadWithErrorString:errorStr];
}

// Check if the account has permission to download
- (BOOL)checkAccessWithDialog:(BOOL)show {
    // for now
    BOOL accessible = [BaseAuthenticator.current.authData[@"username"] hasPrefix:@"Demo."] || BaseAuthenticator.current.authData[@"xboxGamertag"] != nil;
    if (!accessible) {
        [self.progress cancel];
        if (show) {
            [self finishDownloadWithErrorString:@"Minecraft can't be legally installed when logged in with a local account. Please switch to an online account to continue."];
        }
    }
    return accessible;
}

// Check SHA of the file
- (BOOL)checkSHAIgnorePref:(NSString *)sha forFile:(NSString *)path altName:(NSString *)altName logSuccess:(BOOL)logSuccess {
    if (sha.length == 0) {
        // When sha = skip, only check for file existence
        BOOL existence = [NSFileManager.defaultManager fileExistsAtPath:path];
        if (existence) {
            NSLog(@"[MCDL] Warning: couldn't find SHA for %@, have to assume it's good.", path);
        }
        return existence;
    }

    NSData *data = [NSData dataWithContentsOfFile:path];
    if (data == nil) {
        NSLog(@"[MCDL] SHA1 checker: file doesn't exist: %@", altName ? altName : path.lastPathComponent);
        return NO;
    }

    unsigned char digest[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *localSHA = [NSMutableString stringWithCapacity:CC_SHA1_DIGEST_LENGTH * 2];
    for(int i = 0; i < CC_SHA1_DIGEST_LENGTH; i++) {
        [localSHA appendFormat:@"%02x", digest[i]];
    }

    BOOL check = [sha isEqualToString:localSHA];
    if (!check || (getPrefBool(@"general.debug_logging") && logSuccess)) {
        NSLog(@"[MCDL] SHA1 %@ for %@%@",
          (check ? @"passed" : @"failed"), 
          (altName ? altName : path.lastPathComponent),
          (check ? @"" : [NSString stringWithFormat:@" (expected: %@, got: %@)", sha, localSHA]));
    }
    return check;
}

- (BOOL)checkSHA:(NSString *)sha forFile:(NSString *)path altName:(NSString *)altName logSuccess:(BOOL)logSuccess {
    if (getPrefBool(@"general.check_sha")) {
        return [self checkSHAIgnorePref:sha forFile:path altName:altName logSuccess:logSuccess];
    } else {
        return [NSFileManager.defaultManager fileExistsAtPath:path];
    }
}

- (BOOL)checkSHA:(NSString *)sha forFile:(NSString *)path altName:(NSString *)altName {
    return [self checkSHA:sha forFile:path altName:altName logSuccess:altName==nil];
}

@end
