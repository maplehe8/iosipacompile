#!/usr/bin/env python3
"""Run the launcher's runtime selection and release parser on macOS without booting a JVM."""
from pathlib import Path
import subprocess
import tempfile

NATIVES = Path(__file__).resolve().parents[2] / "Natives"
selection = (NATIVES / "LauncherPreferences.m").read_text().split("#pragma mark Java runtime", 1)[1].split("#pragma mark Renderer", 1)[0]
controller = (NATIVES / "LauncherPrefManageJREViewController.m").read_text()


def section(start, end):
    pos = controller.index(start)
    return controller[pos:controller.index(end, pos)]


parser = section("+ (NSDictionary *)parseRuntimeInfo:", "+ (NSString *)validateRuntimeInfo:")
model = (
    section("static BOOL isBundledRuntime(", "- (void)viewDidLoad")
    + section("- (void)refreshSelectedRuntimePaths", "- (UITableViewCell *)tableView:")
    + section("- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:", "#pragma mark Context Menu")
    + section("- (UITableViewCellEditingStyle)tableView:", "- (void)listJREInPath:")
)

# Compile the production selector, release parser and runtime manager actions against
# Foundation. The harness supplies the preferences, bundle root and UIKit types.
source = r'''#import <Foundation/Foundation.h>
#include <assert.h>
#import <objc/runtime.h>
#include <sys/stat.h>
static NSString *bundle;
static NSDictionary *homes;
static id getPrefObject(NSString *key) { return homes; }
static void setPrefObject(NSString *key, id value) { homes = value; }
#define DEFAULT_JRE 0
#define INVALID_JRE INT_MAX
enum { UITableViewRowAnimationNone, UITableViewCellEditingStyleNone, UITableViewCellEditingStyleDelete };
typedef NSInteger UITableViewCellEditingStyle;
@interface UITableView : NSObject
- (void)deselectRowAtIndexPath:(NSIndexPath *)row animated:(BOOL)animated;
- (void)reloadSections:(NSIndexSet *)sections withRowAnimation:(NSInteger)animation;
@end
@interface NSIndexPath (TableRow)
+ (instancetype)indexPathForRow:(NSUInteger)row inSection:(NSUInteger)section;
@property(readonly) NSUInteger row, section;
@end
@implementation NSIndexPath (TableRow)
+ (instancetype)indexPathForRow:(NSUInteger)row inSection:(NSUInteger)section {
    NSUInteger indexes[] = {section, row};
    return [self indexPathWithIndexes:indexes length:2];
}
- (NSUInteger)row { return [self indexAtPosition:1]; }
- (NSUInteger)section { return [self indexAtPosition:0]; }
@end
@interface LauncherPrefManageJREViewController : NSObject
@property(nonatomic) NSMutableDictionary *javaRuntimes;
@property(nonatomic) NSMutableArray<NSNumber *> *sortedJavaVersions;
@property(nonatomic) NSMutableDictionary *selectedRuntimes, *selectedRuntimePaths, *runtimeVersionLabels;
@property(nonatomic) NSIndexPath *installingIndexPath;
+ (NSDictionary *)parseRuntimeInfo:(NSString *)path;
- (void)tableView:(UITableView *)tableView openPickerAtIndexPath:(NSIndexPath *)path minVersion:(NSInteger)version;
@end
''' + selection + r'''
@implementation LauncherPrefManageJREViewController
- (void)tableView:(UITableView *)tableView openPickerAtIndexPath:(NSIndexPath *)path minVersion:(NSInteger)version {
    assert(0);
}
''' + parser + model + r'''
@end
static NSUInteger releaseReads;
@implementation LauncherPrefManageJREViewController (CountReleaseReads)
+ (NSDictionary *)countedRuntimeInfo:(NSString *)path {
    ++releaseReads;
    return [self countedRuntimeInfo:path];
}
@end
static void writeFile(NSString *home, NSString *file, NSString *contents) {
    NSString *path = [home stringByAppendingPathComponent:file];
    assert([NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:NULL]);
    assert([contents writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
}
static void release(NSString *home, NSString *version, NSString *arch, NSString *os) {
    writeFile(home, @"release", [NSString stringWithFormat:@"JAVA_VERSION=\"%@\"\nOS_ARCH=\"%@\"\nOS_NAME=\"%@\"\n", version, arch, os]);
}
static void install(NSString *home, NSString *version) {
    release(home, version, @"aarch64", @"Darwin");
    BOOL legacy = [version hasPrefix:@"1.8."];
    writeFile(home, legacy ? @"lib/jli/libjli.dylib" : @"lib/libjli.dylib", @"fixture");
    writeFile(home, @"lib/server/libjvm.dylib", @"fixture");
    writeFile(home, legacy ? @"lib/rt.jar" : @"lib/modules", @"fixture");
}
int main(int argc, char **argv) { @autoreleasepool {
    Class managerClass = LauncherPrefManageJREViewController.class;
    method_exchangeImplementations(class_getClassMethod(managerClass, @selector(parseRuntimeInfo:)),
                                  class_getClassMethod(managerClass, @selector(countedRuntimeInfo:)));
    NSString *root = @(argv[1]);
    bundle = [root stringByAppendingPathComponent:@"app"];
    NSString *external = [root stringByAppendingPathComponent:@"documents"];
    setenv("POJAV_HOME", external.fileSystemRepresentation, 1);
    NSString *j8 = [bundle stringByAppendingPathComponent:@"java_runtimes/java-8-openjdk"];
    NSString *j25 = [bundle stringByAppendingPathComponent:@"java_runtimes/java-25-openjdk"];
    NSString *custom = [external stringByAppendingPathComponent:@"java_runtimes/custom"];
    homes = @{@"0": @{@"modern":@"17", @"legacy":@"8"}, @"25":@"custom"};
    install(j8, @"1.8.0_472"); install(j25, @"25.0.4");
    assert([getSelectedJavaHome(@"legacy", 8) isEqual:j8]);
    assert([getSelectedJavaHome(@"modern", 25) isEqual:j25]);
    install(custom, @"25-ea");
    assert([getSelectedJavaHome(@"modern", 25) isEqual:custom]);
    release(custom, @"17.0.2", @"aarch64", @"Darwin");
    assert([getSelectedJavaHome(@"modern", 25) isEqual:j25]);
    release(custom, @"25", @"x86_64", @"Darwin");
    assert([getSelectedJavaHome(@"modern", 25) isEqual:j25]);
    release(custom, @"25", @"aarch64", @"Linux");
    assert([getSelectedJavaHome(@"modern", 25) isEqual:j25]);
    for (NSString *file in @[@"lib/libjli.dylib", @"lib/server/libjvm.dylib", @"lib/modules"]) {
        install(custom, @"25");
        writeFile(custom, file, @"");
        assert([getSelectedJavaHome(@"modern", 25) isEqual:j25]);
        [NSFileManager.defaultManager removeItemAtPath:[custom stringByAppendingPathComponent:file] error:NULL];
        assert([getSelectedJavaHome(@"modern", 25) isEqual:j25]);
    }
    install(custom, @"25");
    writeFile(custom, @".installing", @"");
    assert([getSelectedJavaHome(@"modern", 25) isEqual:j25]);
    writeFile(j25, @"lib/server/libjvm.dylib", @"");
    assert(getSelectedJavaHome(@"modern", 25) == nil);

    // The runtime manager distinguishes a bundled home and a same-named import.
    NSString *sameName = [external stringByAppendingPathComponent:@"java_runtimes/java-25-openjdk"];
    install(sameName, @"25"); install(j25, @"25");
    LauncherPrefManageJREViewController *manager = [LauncherPrefManageJREViewController new];
    manager.sortedJavaVersions = [NSMutableArray arrayWithObject:@0];
    manager.javaRuntimes = [NSMutableDictionary new];
    manager.selectedRuntimes = [NSMutableDictionary new];
    manager.runtimeVersionLabels = [NSMutableDictionary new];
    NSIndexPath *bundledRow = [manager addRuntimePath:j25];
    NSIndexPath *importRow = [manager addRuntimePath:sameName];
    NSUInteger beforeRefresh = releaseReads;
    [manager refreshSelectedRuntimePaths];
    assert(releaseReads == beforeRefresh + 1);
    NSUInteger afterRefresh = releaseReads;
    for (int display = 0; display < 100; ++display) {
        assert([manager isSelectedRuntime:j25 version:@25] && ![manager isSelectedRuntime:sameName version:@25]);
        assert([manager.runtimeVersionLabels[j25] isEqual:@"25"] && [manager.runtimeVersionLabels[sameName] isEqual:@"25"]);
    }
    assert(releaseReads == afterRefresh);
    assert([manager isSelectedRuntime:j25 version:@25] && ![manager isSelectedRuntime:sameName version:@25]);
    assert([manager tableView:nil editingStyleForRowAtIndexPath:bundledRow] == UITableViewCellEditingStyleNone);
    assert([manager tableView:nil editingStyleForRowAtIndexPath:importRow] == UITableViewCellEditingStyleDelete);
    [manager tableView:nil didSelectRowAtIndexPath:importRow];
    assert(![manager isSelectedRuntime:j25 version:@25] && [manager isSelectedRuntime:sameName version:@25]);
    assert([getSelectedJavaHome(@"modern", 25) isEqual:sameName]);
    writeFile(sameName, @"lib/modules", @"");
    assert([getSelectedJavaHome(@"modern", 25) isEqual:j25]);
    [manager refreshSelectedRuntimePaths];
    assert([manager isSelectedRuntime:j25 version:@25] && ![manager isSelectedRuntime:sameName version:@25]);
    assert([homes[@"25"] isEqual:@"java-25-openjdk"]);
    install(sameName, @"25");
    [manager tableView:nil didSelectRowAtIndexPath:bundledRow];
    assert([homes[@"25"] isEqual:@"internal"] && [getSelectedJavaHome(@"modern", 25) isEqual:j25]);
    assert([NSFileManager.defaultManager fileExistsAtPath:sameName]);
    [manager tableView:nil didSelectRowAtIndexPath:importRow];
    [manager removeRuntimeAtIndexPath:importRow];
    assert([manager.javaRuntimes[@25] isEqual:@[j25]]);
    assert([manager isSelectedRuntime:j25 version:@25] && [getSelectedJavaHome(@"modern", 25) isEqual:j25]);

    // With external installations only, deleting an unselected row preserves the choice;
    // deleting the active row selects a complete remaining installation of that major.
    NSString *j23a = [external stringByAppendingPathComponent:@"java_runtimes/first-23"];
    NSString *j23b = [external stringByAppendingPathComponent:@"java_runtimes/second-23"];
    install(j23a, @"23"); install(j23b, @"23");
    NSIndexPath *first = [manager addRuntimePath:j23a];
    NSIndexPath *second = [manager addRuntimePath:j23b];
    [manager tableView:nil didSelectRowAtIndexPath:first];
    [manager removeRuntimeAtIndexPath:second];
    assert([homes[@"23"] isEqual:@"first-23"]);
    [manager addRuntimePath:j23b];
    [manager removeRuntimeAtIndexPath:first];
    assert([homes[@"23"] isEqual:@"second-23"]);

    // Optionally inspect the actual staged runtimes without executing any of their code.
    if (argc == 3) {
        for (NSNumber *major in @[@8, @17, @21, @25]) {
            NSString *path = [@(argv[2]) stringByAppendingPathComponent:[NSString stringWithFormat:@"java-%@-openjdk", major]];
            assert(isUsableJavaHome(path, major.integerValue));
        }
    }
    puts("Runtime selection checks passed.");
} }
'''

if __name__ == "__main__":
    import argparse
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--staged-runtimes", type=Path)
    args = cli.parse_args()
    with tempfile.TemporaryDirectory() as temporary:
        root = Path(temporary)
        test = root / "runtime-selection.m"
        binary = root / "runtime-selection"
        test.write_text(source.replace("NSBundle.mainBundle.bundlePath", "bundle"))
        subprocess.run(["xcrun", "clang", "-fobjc-arc", "-Wno-incompatible-pointer-types", "-framework", "Foundation", str(test), "-o", str(binary)], check=True)
        command = [str(binary), temporary]
        if args.staged_runtimes:
            command.append(str(args.staged_runtimes.resolve()))
        subprocess.run(command, check=True)
