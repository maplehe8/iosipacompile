#import "TrackedTextField.h"
#include "glfw_keycodes.h"

extern bool isUseStackQueueCall;

@interface TrackedTextField()
@property(nonatomic, copy) NSString *committedText;
@property(nonatomic) NSUInteger lastTextPos;
@property(nonatomic) NSUInteger textUpdateDepth;
@property(nonatomic) CGFloat lastPointX;
@end

@implementation TrackedTextField

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.committedText = self.text ?: @"";
        [self addTarget:self action:@selector(syncCommittedText) forControlEvents:UIControlEventEditingChanged];
    }
    return self;
}

- (void)tapKey:(int)key count:(NSUInteger)count {
    for (NSUInteger i = 0; i < count; i++) {
        self.sendKey(key, 0, 1, 0);
        self.sendKey(key, 0, 0, 0);
    }
}

static NSUInteger scalarCount(NSString *text, NSUInteger start, NSUInteger end) {
    NSString *slice = [text substringWithRange:NSMakeRange(start, end - start)];
    return [slice lengthOfBytesUsingEncoding:NSUTF32LittleEndianStringEncoding] / sizeof(uint32_t);
}

- (void)moveCursorInText:(NSString *)text from:(NSUInteger)from to:(NSUInteger)to {
    if (from < to) {
        [self tapKey:GLFW_KEY_DPAD_RIGHT count:scalarCount(text, from, to)];
    } else if (from > to) {
        [self tapKey:GLFW_KEY_DPAD_LEFT count:scalarCount(text, to, from)];
    }
}

- (void)sendText:(NSString *)text {
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar first = [text characterAtIndex:i];
        jint codepoint = first;
        if (CFStringIsSurrogateHighCharacter(first) && i + 1 < text.length &&
            CFStringIsSurrogateLowCharacter([text characterAtIndex:i+1])) {
            codepoint = CFStringGetLongCharacterForSurrogatePair(first, [text characterAtIndex:++i]);
        }
        if (isUseStackQueueCall && self.sendCharMods) {
            self.sendCharMods(codepoint, 0);
        } else {
            self.sendChar(codepoint);
        }
    }
}

- (void)syncCommittedText {
    if (self.textUpdateDepth || self.markedTextRange) return;
    NSString *previous = self.committedText ?: @"";
    NSString *current = self.text ?: @"";
    if ([previous isEqualToString:current]) return;

    NSUInteger oldCursor = MIN(self.lastTextPos, previous.length);
    UITextRange *selection = self.selectedTextRange;
    NSUInteger newCursor = selection ? [self offsetFromPosition:self.beginningOfDocument toPosition:selection.start] : current.length;
    newCursor = MIN(newCursor, current.length);

    // The game already contains the committed prefix and suffix. Preserve both around the edit.
    NSUInteger start = 0, oldEnd = previous.length, newEnd = current.length;
    while (start < oldCursor && start < newCursor && [previous characterAtIndex:start] == [current characterAtIndex:start]) {
        start++;
    }
    if (start && CFStringIsSurrogateHighCharacter([previous characterAtIndex:start-1])) start--;
    while (oldEnd > oldCursor && newEnd > newCursor && [previous characterAtIndex:oldEnd-1] == [current characterAtIndex:newEnd-1]) {
        oldEnd--;
        newEnd--;
    }
    if (oldEnd < previous.length && CFStringIsSurrogateLowCharacter([previous characterAtIndex:oldEnd])) {
        oldEnd++;
        newEnd++;
    }

    [self moveCursorInText:previous from:oldCursor to:oldEnd];
    [self tapKey:GLFW_KEY_BACKSPACE count:scalarCount(previous, start, oldEnd)];
    [self sendText:[current substringWithRange:NSMakeRange(start, newEnd-start)]];
    [self moveCursorInText:current from:newEnd to:newCursor];
    self.committedText = current;
    self.lastTextPos = newCursor;
}

- (void)setMarkedText:(NSString *)text selectedRange:(NSRange)range {
    self.textUpdateDepth++;
    [super setMarkedText:text selectedRange:range];
    self.textUpdateDepth--;
    [self syncCommittedText];
}

- (void)setAttributedMarkedText:(NSAttributedString *)text selectedRange:(NSRange)range {
    self.textUpdateDepth++;
    [super setAttributedMarkedText:text selectedRange:range];
    self.textUpdateDepth--;
    [self syncCommittedText];
}

- (void)unmarkText {
    self.textUpdateDepth++;
    [super unmarkText];
    self.textUpdateDepth--;
    [self syncCommittedText];
}

- (void)insertText:(NSString *)text {
    self.textUpdateDepth++;
    [super insertText:text];
    self.textUpdateDepth--;
    [self syncCommittedText];
}

- (void)deleteBackward {
    if (!self.markedTextRange && (self.text.length == 0 || [self.text isEqualToString:@" "])) {
        // Allow deleting existing game text beyond the field's initial placeholder.
        [self tapKey:GLFW_KEY_BACKSPACE count:1];
        return;
    }
    self.textUpdateDepth++;
    [super deleteBackward];
    self.textUpdateDepth--;
    [self syncCommittedText];
}

- (BOOL)hasText {
    return YES;
}

- (void)setText:(NSString *)text {
    [super setText:text];
    self.committedText = text ?: @"";
    self.lastTextPos = text.length;
}

- (void)beginFloatingCursorAtPoint:(CGPoint)point {
    [super beginFloatingCursorAtPoint:point];
    self.lastPointX = point.x;
}

- (void)updateFloatingCursorAtPoint:(CGPoint)point {
    [super updateFloatingCursorAtPoint:point];
    if (self.markedTextRange || self.lastPointX == 0 || (self.lastTextPos > 0 && self.lastTextPos < self.text.length)) return;
    CGFloat diff = point.x - self.lastPointX;
    if (ABS(diff) < 8) return;
    self.lastPointX = point.x;
    [self tapKey:(diff > 0 ? GLFW_KEY_DPAD_RIGHT : GLFW_KEY_DPAD_LEFT) count:1];
}

- (void)endFloatingCursor {
    [super endFloatingCursor];
    self.lastPointX = 0;
}

- (UITextPosition *)closestPositionToPoint:(CGPoint)point {
    UITextPosition *position = [super closestPositionToPoint:point];
    if (position && !self.textUpdateDepth && !self.markedTextRange && [self.committedText isEqualToString:self.text]) {
        NSUInteger start = [self offsetFromPosition:self.beginningOfDocument toPosition:position];
        [self moveCursorInText:self.text from:self.lastTextPos to:start];
        self.lastTextPos = start;
    }
    return position;
}

@end
