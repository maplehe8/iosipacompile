#import <UIKit/UIKit.h>

@interface LauncherPrefManageJREViewController : UITableViewController

+ (NSDictionary *)parseRuntimeInfo:(NSString *)path;

@end

