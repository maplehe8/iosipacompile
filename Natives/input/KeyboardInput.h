#import <UIKit/UIKit.h>

@interface KeyboardInput : NSObject

+ (void)initKeycodeTable;
+ (NSString *)textForKeycode:(int)keycode shift:(BOOL)shift capsLock:(BOOL)capsLock;
+ (BOOL)sendKeyEvent:(UIKey *)key down:(BOOL)isDown;

@end
