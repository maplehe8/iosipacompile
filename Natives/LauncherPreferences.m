#import "config.h"
#import "utils.h"
#import "LauncherPreferences.h"
#import "LauncherPrefManageJREViewController.h"
#include <sys/stat.h>
#import "PLPreferences.h"
#import "UIKit+hook.h"
#import <CoreFoundation/CoreFoundation.h>

static PLPreferences* pref;

void loadPreferences(BOOL reset) {
    assert(getenv("POJAV_HOME"));
    if (reset) {
        [pref reset];
    } else {
        pref = [[PLPreferences alloc] initWithAutomaticMigrator];
    }
}

void toggleIsolatedPref(BOOL forceEnable) {
    if (!pref.instancePath) {
        pref.instancePath = [NSString stringWithFormat:@"%s/launcher_preferences.plist", getenv("POJAV_GAME_DIR")];
    }
    [pref toggleIsolationForced:forceEnable];
}

id getPrefObject(NSString *key) {
    return [pref getObject:key];
}
BOOL getPrefBool(NSString *key) {
    return [getPrefObject(key) boolValue];
}
float getPrefFloat(NSString *key) {
    return [getPrefObject(key) floatValue];
}
NSInteger getPrefInt(NSString *key) {
    return [getPrefObject(key) intValue];
}

void setPrefObject(NSString *key, id value) {
    [pref setObject:key value:value];
}
void setPrefBool(NSString *key, BOOL value) {
    setPrefObject(key, @(value));
}
void setPrefFloat(NSString *key, float value) {
    setPrefObject(key, @(value));
}
void setPrefInt(NSString *key, NSInteger value) {
    setPrefObject(key, @(value));
}

void resetWarnings() {
    for (int i = 0; i < pref.globalPref[@"warnings"].count; i++) {
        NSString *key = pref.globalPref[@"warnings"].allKeys[i];
        pref.globalPref[@"warnings"][key] = @YES;
    }
}

#pragma mark Safe area

CGRect getSafeArea(CGRect screenBounds) {
    UIEdgeInsets safeArea = UIEdgeInsetsFromString(getPrefObject(@"control.control_safe_area"));
    if (screenBounds.size.width < screenBounds.size.height) {
        safeArea = UIEdgeInsetsMake(safeArea.right, safeArea.top, safeArea.left, safeArea.bottom);
    }
    return UIEdgeInsetsInsetRect(screenBounds, safeArea);
}

void setSafeArea(CGSize screenSize, CGRect frame) {
    UIEdgeInsets safeArea;
    // TODO: make safe area consistent across opposite orientations?
    if (screenSize.width < screenSize.height) {
        safeArea = UIEdgeInsetsMake(
            frame.origin.x,
            screenSize.height - CGRectGetMaxY(frame),
            screenSize.width - CGRectGetMaxX(frame),
            frame.origin.y);
    } else {
        safeArea = UIEdgeInsetsMake(
            frame.origin.y,
            frame.origin.x,
            screenSize.height - CGRectGetMaxY(frame),
            screenSize.width - CGRectGetMaxX(frame));
    }
    setPrefObject(@"control.control_safe_area", NSStringFromUIEdgeInsets(safeArea));
}

UIEdgeInsets getDefaultSafeArea() {
    UIEdgeInsets safeArea = UIApplication.sharedApplication.windows.firstObject.safeAreaInsets;
    CGSize screenSize = UIScreen.mainScreen.bounds.size;
    if (screenSize.width < screenSize.height) {
        safeArea.left = safeArea.top;
        safeArea.right = safeArea.bottom;
    }
    safeArea.top = safeArea.bottom = 0;
    return safeArea;
}

#pragma mark Java runtime

static BOOL runtimeHasFile(NSString *home, NSString *relativePath) {
    NSString *path = [home stringByAppendingPathComponent:relativePath];
    struct stat info;
    return stat(path.fileSystemRepresentation, &info) == 0 && S_ISREG(info.st_mode) && info.st_size > 0;
}

static BOOL isUsableJavaHome(NSString *path, NSInteger major) {
    if ([NSFileManager.defaultManager fileExistsAtPath:[path stringByAppendingPathComponent:@".installing"]]) return NO;
    NSDictionary *release = [LauncherPrefManageJREViewController parseRuntimeInfo:path];
    NSString *version = release[@"JAVA_VERSION"];
    NSInteger actualMajor = [version hasPrefix:@"1.8.0"] ? 8 : version.integerValue;
    if (major <= 0 || actualMajor != major || ![release[@"OS_ARCH"] isEqual:@"aarch64"] || ![release[@"OS_NAME"] isEqual:@"Darwin"]) {
        return NO;
    }
    NSString *jli = major == 8 ? @"lib/jli/libjli.dylib" : @"lib/libjli.dylib";
    return runtimeHasFile(path, jli) && runtimeHasFile(path, major == 8 ? @"lib/rt.jar" : @"lib/modules")
        && (runtimeHasFile(path, @"lib/server/libjvm.dylib") || runtimeHasFile(path, @"lib/client/libjvm.dylib"));
}

NSString *getJavaHomeForVersion(NSString *version, NSString *selection) {
    if (version.integerValue <= 0) return nil;
    if ([selection isKindOfClass:NSString.class] && ![selection isEqualToString:@"internal"]) {
        NSString *path = [NSString stringWithFormat:@"%s/java_runtimes/%@", getenv("POJAV_HOME"), selection];
        if (isUsableJavaHome(path, version.integerValue)) return path;
        NSLog(@"[JavaLauncher] Skipping incomplete or incompatible imported Java %@ runtime at %@", version, selection);
    }
    NSString *name = [NSString stringWithFormat:@"java_runtimes/java-%@-openjdk", version];
    NSString *bundledPath = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:name];
    return isUsableJavaHome(bundledPath, version.integerValue) ? bundledPath : nil;
}

NSString* getSelectedJavaHome(NSString* defaultJRETag, int minVersion) {
    NSDictionary *homes = getPrefObject(@"java.java_homes");
    NSString *preferred = homes[@"0"][defaultJRETag];
    NSString *bundledRoot = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"java_runtimes"];
    NSMutableSet *versions = [NSMutableSet setWithArray:homes.allKeys ?: @[]];
    for (NSString *directory in [NSFileManager.defaultManager contentsOfDirectoryAtPath:bundledRoot error:nil]) {
        NSArray *parts = [directory componentsSeparatedByString:@"-"];
        if (parts.count == 3 && [parts[0] isEqualToString:@"java"] && [parts[2] isEqualToString:@"openjdk"]) {
            [versions addObject:parts[1]];
        }
    }
    NSInteger bestVersion = NSIntegerMax;
    NSString *bestHome = nil;
    for (NSString *version in versions) {
        if (version.intValue < MAX(minVersion, 1)) {
            continue;
        }
        NSString *path = getJavaHomeForVersion(version, homes[version]);
        if (!path) continue;
        if ([version isEqualToString:preferred]) {
            return path;
        }
        if (version.integerValue < bestVersion) {
            bestVersion = version.integerValue;
            bestHome = path;
        }
    }
    if (bestHome) {
        return bestHome;
    }
    NSLog(@"Error: requested Java >= %d was not installed!", minVersion);
    return nil;
}

#pragma mark Renderer
NSArray* getRendererKeys(BOOL containsDefault) {
    NSMutableArray *array = @[
        @"auto",
        @ RENDERER_NAME_GL4ES,
        @ RENDERER_NAME_MTL_ANGLE,
        @ RENDERER_NAME_MOBILEGLUES,
        @ RENDERER_NAME_VK_ZINK
    ].mutableCopy;

    if (containsDefault) {
        [array insertObject:@"(default)" atIndex:0];
    }
    
    return array;
}

NSArray* getRendererNames(BOOL containsDefault) {
    NSMutableArray *array;

    array = @[
        localize(@"preference.title.renderer.debug.auto", nil),
        localize(@"preference.title.renderer.debug.gl4es", nil),
        localize(@"preference.title.renderer.debug.angle", nil),
        localize(@"preference.title.renderer.debug.mg", nil),
        localize(@"preference.title.renderer.debug.zink", nil)
    ].mutableCopy;

    if (containsDefault) {
        [array insertObject:@"(default)" atIndex:0];
    }

    return array;
}
