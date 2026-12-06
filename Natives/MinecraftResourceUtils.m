#include <CommonCrypto/CommonDigest.h>

#import "authenticator/BaseAuthenticator.h"
#import "LauncherNavigationController.h"
#import "LauncherPreferences.h"
#import "MinecraftResourceUtils.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

@implementation MinecraftResourceUtils

// Handle inheritsFrom
+ (void)processVersion:(NSMutableDictionary *)json inheritsFrom:(NSMutableDictionary *)inheritsFrom {
    [self insertSafety:inheritsFrom from:json arr:@[
        @"assetIndex", @"assets", @"id",
        @"inheritsFrom",
        @"mainClass", @"minecraftArguments",
        @"optifineLib", @"releaseTime", @"time", @"type"
    ]];
    inheritsFrom[@"arguments"] = json[@"arguments"];

    if (!inheritsFrom[@"libraries"]) inheritsFrom[@"libraries"] = [NSMutableArray new];
    for (NSDictionary *lib in json[@"libraries"]) {
        NSArray *parts = [lib[@"name"] componentsSeparatedByString:@":"];
        if (parts.count < 3) continue;
        // Match group, artifact and optional classifier. Only the version can differ.
        NSUInteger index = [inheritsFrom[@"libraries"] indexOfObjectPassingTest:^BOOL(NSDictionary *existing, NSUInteger idx, BOOL *stop) {
            NSArray *other = [existing[@"name"] componentsSeparatedByString:@":"];
            return other.count == parts.count && [parts[0] isEqual:other[0]] && [parts[1] isEqual:other[1]]
                && (parts.count == 3 || [parts[3] isEqual:other[3]]);
        }];
        if (index == NSNotFound) {
            [inheritsFrom[@"libraries"] addObject:lib];
        } else {
            inheritsFrom[@"libraries"][index] = lib;
        }
    }

    //inheritsFrom[@"inheritsFrom"] = nil;
}

+ (void)insertSafety:(NSMutableDictionary *)targetVer from:(NSDictionary *)fromVer arr:(NSArray *)arr {
    for (NSString *key in arr) {
        if (([fromVer[key] isKindOfClass:NSString.class] && [fromVer[key] length] > 0) || targetVer[key] == nil) {
            targetVer[key] = fromVer[key];
        } else {
            NSLog(@"[MCDL] insertSafety: how to insert %@?", key);
        }
    }
}

+ (NSInteger)numberOfArgsToSkipForArg:(NSString *)arg {
    if (![arg isKindOfClass:NSString.class]) {
        // Skip non-string arg
        return 1;
    } else if ([arg hasPrefix:@"-cp"]) {
        // Skip "-cp <classpath>"
        return 2;
    } else if ([arg hasPrefix:@"-Djava.library.path="]) {
        return 1;
    } else if ([arg hasPrefix:@"-XX:HeapDumpPath"]) {
        return 1;
    } else {
        return 0;
    }
}

+ (void)tweakVersionJson:(NSMutableDictionary *)json {
    // Exclude some libraries
    for (NSMutableDictionary *library in json[@"libraries"]) {
        // An entry can supply a Java jar alongside desktop native classifiers.
        // Coordinate-only native entries in old Forge profiles have no downloads.
        BOOL nativeOnly = (library[@"downloads"][@"classifiers"] || library[@"natives"]) && !library[@"downloads"][@"artifact"];
        library[@"skip"] = @(nativeOnly || [library[@"name"] hasPrefix:@"org.lwjgl"]);
        if ([library[@"skip"] boolValue]) continue;

        NSArray *parts = [library[@"name"] componentsSeparatedByString:@":"];
        if (parts.count < 3) continue;
        NSString *versionStr = parts[2];
        NSArray<NSString *> *version = [versionStr componentsSeparatedByString:@"."];
        if ([library[@"name"] hasPrefix:@"net.java.dev.jna:jna:"]) {
            // Special handling for LabyMod 1.8.9 and Forge 1.12.2(?)
            // we have libjnidispatch 5.13.0 in Frameworks directory
            uint32_t bundledVer = 5 << 16 | 13 << 8 | 0;
            NSUInteger minor = version.count > 1 ? version[1].integerValue : 0;
            NSUInteger patch = version.count > 2 ? version[2].integerValue : 0;
            NSUInteger requiredVer = (version[0].integerValue << 16) | (minor << 8) | patch;
            if (requiredVer > bundledVer) {
                NSLog(@"[MCDL] Warning: JNA version required by %@ is %@ > 5.13.0, skipping JNA replacement.", json[@"id"], versionStr);
                continue;
            }
            library[@"name"] = @"net.java.dev.jna:jna:5.13.0";
            library[@"downloads"] = @{@"artifact": @{
                @"path": @"net/java/dev/jna/jna/5.13.0/jna-5.13.0.jar",
                @"url": @"https://repo.maven.apache.org/maven2/net/java/dev/jna/jna/5.13.0/jna-5.13.0.jar",
                @"sha1": @"1200e7ebeedbe0d10062093f32925a912020e747",
                @"size": @1879325
            }};
        } else if ([library[@"name"] hasPrefix:@"org.ow2.asm:asm-all:"]) {
            // Early versions of the ASM library get repalced with 5.0.4 because Pojav's LWJGL is compiled for
            // Java 8, which is not supported by old ASM versions. Mod loaders like Forge, which depend on this
            // library, often include lwjgl in their class transformations, which causes errors with old ASM versions.
            if(version[0].intValue >= 5) continue;
            library[@"name"] = @"org.ow2.asm:asm-all:5.0.4";
            library[@"downloads"] = @{@"artifact": @{
                @"path": @"org/ow2/asm/asm-all/5.0.4/asm-all-5.0.4.jar",
                @"sha1": @"e6244859997b3d4237a552669279780876228909",
                @"url": @"https://repo.maven.apache.org/maven2/org/ow2/asm/asm-all/5.0.4/asm-all-5.0.4.jar",
                @"size": @241810
            }};
        }
    }

    // Add the client as a library
    NSMutableDictionary *client = [[NSMutableDictionary alloc] init];
    client[@"downloads"] = [[NSMutableDictionary alloc] init];
    if (json[@"downloads"][@"client"] == nil) {
        client[@"downloads"][@"artifact"] = [[NSMutableDictionary alloc] init];
        client[@"skip"] = @YES;
    } else {
        client[@"downloads"][@"artifact"] = json[@"downloads"][@"client"];
    }
    client[@"downloads"][@"artifact"][@"path"] = [NSString stringWithFormat:@"../versions/%1$@/%1$@.jar", json[@"id"]];
    client[@"name"] = [NSString stringWithFormat:@"%@.jar", json[@"id"]];
    [json[@"libraries"] addObject:client];

    // Parse Forge 1.17+ additional JVM Arguments
    if (json[@"inheritsFrom"] == nil || json[@"arguments"][@"jvm"] == nil) {
        return;
    }
    json[@"arguments"][@"jvm_processed"] = [[NSMutableArray alloc] init];
    NSDictionary *varArgMap = @{
        @"${classpath_separator}": @":",
        @"${library_directory}": [NSString stringWithFormat:@"%s/libraries", getenv("POJAV_GAME_DIR")],
        @"${version_name}": json[@"id"]
    };
    int argsToSkip = 0;
    for (NSString *arg in json[@"arguments"][@"jvm"]) {
        if (argsToSkip == 0) {
            argsToSkip = [self numberOfArgsToSkipForArg:arg];
        }
        if (argsToSkip == 0) {
            NSString *argStr = arg;
            for (NSString *key in varArgMap.allKeys) {
                argStr = [argStr stringByReplacingOccurrencesOfString:key withString:varArgMap[key]];
            }
            [json[@"arguments"][@"jvm_processed"] addObject:argStr];
        } else {
            argsToSkip--;
        }
    }
}

+ (NSObject *)findVersion:(NSString *)version inList:(NSArray *)list {
    return [list filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"(id == %@)", version]].firstObject;
}

+ (NSObject *)findNearestVersion:(NSObject *)version expectedType:(int)type {
    if (type != TYPE_RELEASE && type != TYPE_SNAPSHOT) {
        // Only support finding for releases and snapshot for now
        return nil;
    }

    if ([version isKindOfClass:NSString.class] || [[version valueForKey:@"type"] isEqual:@"custom"]) {
        NSString *versionId = [version isKindOfClass:NSString.class] ? (id)version : [version valueForKey:@"id"];
        NSDictionary *local = parseJSONFromFile([NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json", getenv("POJAV_GAME_DIR"), versionId]);
        version = [self findVersion:local[@"inheritsFrom"] ?: versionId inList:remoteVersionList];
    }

    NSUInteger index = version ? [remoteVersionList indexOfObject:version] : NSNotFound;
    if (index == NSNotFound) return nil;
    NSString *target = type == TYPE_RELEASE ? @"release" : @"snapshot";
    if ([[version valueForKey:@"type"] isEqual:target]) return version;

    if (type == TYPE_RELEASE) {
        for (NSInteger i = (NSInteger)index - 1; i >= 0; i--) {
            if ([remoteVersionList[i][@"type"] isEqual:target]) return remoteVersionList[i];
        }
    }
    for (NSUInteger i = index + 1; i < remoteVersionList.count; i++) {
        if ([remoteVersionList[i][@"type"] isEqual:target]) return remoteVersionList[i];
    }
    return nil;
}

@end
