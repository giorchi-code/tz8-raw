// TZ8 Converter for the Mac: Lumix DMC-TZ8 .TZR files to DNG, with the metadata of the JPEG. AppKit only, macOS 11 or later.
// The conversion is in core/tz8core.c. This product includes DNG technology under license by Adobe.
#import <Cocoa/Cocoa.h>
#include "../core/tz8core.h"

typedef NS_ENUM(NSInteger, State) { Waiting, Working, Ok, Warning, Error, NoJpeg, Skipped };

@interface Item : NSObject
@property (copy) NSURL *url;
@property (copy) NSURL *dng;
@property (copy) NSString *text;
@property (copy) NSString *details;
@property State state;
@end
@implementation Item
@end

@class App;

// the whole window accepts dropped files and folders; the box at the top lights up and can be clicked
@interface DropZone : NSView
@property (weak) App *app;
@property BOOL over;
- (void)setLit:(BOOL)on;
@end
@interface Background : NSView
@property (weak) App *app;
@property (weak) DropZone *dropZone;
@end

@interface App : NSObject <NSApplicationDelegate, NSTableViewDataSource, NSTableViewDelegate>
@property (strong) NSWindow *window;
@property (strong) DropZone *dropZone;
@property (strong) NSTableView *table;
@property (strong) NSTextView *detailsView;
@property (strong) NSButton *nextTo, *elsewhere, *choose, *overwrite, *repair, *convertButton, *clearButton, *addButton, *showButton;
@property (strong) NSPopUpButton *compression;
@property (strong) NSTextField *pathField, *summary;
@property (strong) NSProgressIndicator *bar;
@property (strong) NSMutableArray<Item *> *items;
@property (copy) NSURL *folder;
@property BOOL busy;
- (void)addURLs:(NSArray<NSURL *> *)urls;
- (void)chooseFiles:(id)sender;
@end

@implementation DropZone
- (void)setLit:(BOOL)on { self.over = on; [self setNeedsDisplay:YES]; }
- (void)mouseDown:(NSEvent *)e { [self.app chooseFiles:self]; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (void)drawRect:(NSRect)r {
    NSBezierPath *p = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 1.5, 1.5) xRadius:10 yRadius:10];
    NSColor *c = self.over ? [NSColor controlAccentColor] : [NSColor secondaryLabelColor];
    [[c colorWithAlphaComponent:self.over ? 0.12 : 0.05] setFill]; [p fill];
    CGFloat dash[2] = {7, 5}; [p setLineDash:dash count:2 phase:0]; [p setLineWidth:2];
    [[c colorWithAlphaComponent:self.over ? 1.0 : 0.5] setStroke]; [p stroke];
}
@end

@implementation Background
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)d { [self.dropZone setLit:YES]; return NSDragOperationCopy; }
- (void)draggingExited:(id<NSDraggingInfo>)d { [self.dropZone setLit:NO]; }
- (BOOL)performDragOperation:(id<NSDraggingInfo>)d {
    [self.dropZone setLit:NO];
    NSArray *u = [[d draggingPasteboard] readObjectsForClasses:@[[NSURL class]] options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}];
    if (!u.count) return NO;
    [self.app addURLs:u]; return YES;
}
@end

static BOOL isTZR(NSURL *u) {
    return [u.pathExtension.lowercaseString isEqualToString:@"tzr"] && ![u.lastPathComponent hasPrefix:@"._"];
}

@implementation App

// ---------------------------------------------------------------- list
- (void)addURLs:(NSArray<NSURL *> *)urls {
    if (self.busy) { self.summary.stringValue = @"Wait until the conversion is over, then add more files."; return; }
    NSMutableArray<NSURL *> *found = [NSMutableArray array]; NSFileManager *fm = [NSFileManager defaultManager];
    for (NSURL *u in urls) {
        BOOL dir = NO;
        if (![fm fileExistsAtPath:u.path isDirectory:&dir]) continue;
        if (dir) { for (NSString *s in [fm enumeratorAtPath:u.path]) { NSURL *f = [u URLByAppendingPathComponent:s]; if (isTZR(f)) [found addObject:f]; } }
        else if (isTZR(u)) [found addObject:u];
    }
    [found sortUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) { return [a.path localizedStandardCompare:b.path]; }];
    NSMutableSet *seen = [NSMutableSet set]; for (Item *v in self.items) [seen addObject:v.url.path];
    NSUInteger before = self.items.count;
    for (NSURL *u in found) {
        if ([seen containsObject:u.path]) continue;
        [seen addObject:u.path];
        Item *v = [[Item alloc] init]; v.url = u; v.text = @"waiting"; v.details = u.path; [self.items addObject:v];
    }
    [self.table reloadData];
    self.summary.stringValue = self.items.count == before ? @"No new .TZR file in the selection."
                                                          : [NSString stringWithFormat:@"%lu files in the list.", (unsigned long)self.items.count];
    [self update];
}
- (void)chooseFiles:(id)sender {
    NSOpenPanel *p = [NSOpenPanel openPanel];
    p.message = @"Choose the .TZR files or the folders that contain them"; p.prompt = @"Add";
    p.canChooseFiles = YES; p.canChooseDirectories = YES; p.allowsMultipleSelection = YES;
    if ([p runModal] == NSModalResponseOK) [self addURLs:p.URLs];
}
- (void)clearList:(id)sender {
    if (self.busy) return;
    [self.items removeAllObjects]; [self.table reloadData]; self.detailsView.string = @""; self.bar.doubleValue = 0;
    self.summary.stringValue = @"List empty."; [self update];
}
- (void)showInFinder:(id)sender {
    NSMutableArray *u = [NSMutableArray array]; for (Item *v in self.items) if (v.dng) [u addObject:v.dng];
    if (u.count) [[NSWorkspace sharedWorkspace] activateFileViewerSelectingURLs:u];
}

// ---------------------------------------------------------------- destination
- (void)changeDestination:(NSButton *)sender {
    if (sender == self.elsewhere && !self.folder) [self chooseFolder:sender];
    BOOL other = sender == self.elsewhere && self.folder != nil;
    self.nextTo.state = other ? NSControlStateValueOff : NSControlStateValueOn;
    self.elsewhere.state = other ? NSControlStateValueOn : NSControlStateValueOff;
}
- (void)chooseFolder:(id)sender {
    NSOpenPanel *p = [NSOpenPanel openPanel];
    p.message = @"Folder for the DNG files"; p.prompt = @"Choose";
    p.canChooseFiles = NO; p.canChooseDirectories = YES; p.canCreateDirectories = YES;
    if ([p runModal] != NSModalResponseOK || !p.URL) return;
    self.folder = p.URL; self.pathField.stringValue = p.URL.path;
    self.nextTo.state = NSControlStateValueOff; self.elsewhere.state = NSControlStateValueOn;
}

- (void)update {
    BOOL dng = NO; for (Item *v in self.items) if (v.dng) dng = YES;
    self.convertButton.enabled = !self.busy && self.items.count > 0; self.clearButton.enabled = self.convertButton.enabled;
    self.addButton.enabled = !self.busy; self.showButton.enabled = !self.busy && dng;
    for (NSControl *b in @[self.nextTo, self.elsewhere, self.choose, self.overwrite, self.repair, self.compression]) b.enabled = !self.busy;
}

// ---------------------------------------------------------------- conversion
- (void)convert:(id)sender {
    if (self.busy || !self.items.count) return;
    NSMutableArray<Item *> *jobs = [NSMutableArray array];
    for (Item *v in self.items) if (v.state == Waiting) [jobs addObject:v];
    if (!jobs.count) [jobs addObjectsFromArray:self.items];
    NSURL *dest = self.elsewhere.state == NSControlStateValueOn ? self.folder : nil;
    int flags = (self.repair.state == NSControlStateValueOn ? TZ8_REPAIR : 0) | (self.compression.indexOfSelectedItem == 1 ? TZ8_LOSSLESS : 0);
    BOOL overwrite = self.overwrite.state == NSControlStateValueOn;
    [[NSUserDefaults standardUserDefaults] setInteger:self.compression.indexOfSelectedItem forKey:@"compression"];
    self.busy = YES; self.bar.maxValue = jobs.count; self.bar.doubleValue = 0;
    self.summary.stringValue = @"Converting…"; [self update];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        int count[7] = {0}; NSMutableSet *used = [NSMutableSet set];
        for (Item *v in jobs) { @autoreleasepool {
            dispatch_async(dispatch_get_main_queue(), ^{ v.state = Working; v.text = @"converting…"; [self refresh:v]; });
            NSURL *dir = dest ? dest : [v.url URLByDeletingLastPathComponent];
            NSURL *dng = [dir URLByAppendingPathComponent:[[[v.url URLByDeletingPathExtension] lastPathComponent] stringByAppendingString:@".DNG"]];
            State s; NSString *t = nil, *d; NSURL *made = nil;
            if ([used containsObject:dng.path]) {
                s = Error; t = @"another file has the same name: choose “next to its .TZR”"; d = dng.path;
            } else if (!overwrite && [[NSFileManager defaultManager] fileExistsAtPath:dng.path]) {
                s = Skipped; t = @"skipped: the DNG already exists"; d = dng.path; made = dng;
            } else {
                char *m = calloc(1, 8192);
                int r = m ? tz8_convert(v.url.fileSystemRepresentation, NULL, dng.fileSystemRepresentation, flags, m, 8192) : TZ8_ERROR;
                NSString *msg = m ? [NSString stringWithUTF8String:m] : nil; free(m); if (!msg) msg = @"";
                d = [msg stringByAppendingFormat:@"\nDNG: %@", dng.path]; NSString *warning = nil, *last = @"error";
                for (NSString *l in [msg componentsSeparatedByString:@"\n"]) {
                    if (!l.length) continue;
                    last = l;
                    if (!warning && [l hasPrefix:@"WARNING: "]) warning = [l substringFromIndex:9];
                    if ([l hasPrefix:@"ERROR: "]) t = [l substringFromIndex:7];
                }
                if (r == TZ8_ERROR) { s = Error; t = last; }
                else { made = dng; s = r == TZ8_NO_JPEG ? NoJpeg : r == TZ8_WARNING ? Warning : Ok;
                       if (s == Warning) t = warning ? warning : @"converted with warnings"; else if (s == Ok || !t) t = dng.lastPathComponent; }
            }
            [used addObject:dng.path]; count[s]++;
            dispatch_async(dispatch_get_main_queue(), ^{
                v.state = s; v.text = t; v.details = d; v.dng = made; self.bar.doubleValue += 1; [self refresh:v]; });
        } }
        int ok = count[Ok], wa = count[Warning], er = count[Error], nj = count[NoJpeg], sk = count[Skipped];
        dispatch_async(dispatch_get_main_queue(), ^{
            NSMutableString *r = [NSMutableString stringWithFormat:@"Done: %d converted", ok + wa + nj];
            if (nj) [r appendFormat:@", %d without metadata because the JPEG is missing", nj];
            if (wa) [r appendFormat:@", %d with warnings", wa];
            if (er) [r appendFormat:@", %d not converted", er];
            if (sk) [r appendFormat:@", %d skipped", sk];
            [r appendString:@". Select a file for the details."];
            self.summary.stringValue = r; self.busy = NO; [self update];
        });
    });
}
- (void)refresh:(Item *)v {
    NSUInteger i = [self.items indexOfObjectIdenticalTo:v]; if (i == NSNotFound) return;
    [self.table reloadDataForRowIndexes:[NSIndexSet indexSetWithIndex:i] columnIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 3)]];
    if (self.table.selectedRow == (NSInteger)i) self.detailsView.string = v.details;
}

// ---------------------------------------------------------------- table
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return (NSInteger)self.items.count; }
- (NSView *)tableView:(NSTableView *)t viewForTableColumn:(NSTableColumn *)c row:(NSInteger)r {
    Item *v = self.items[(NSUInteger)r]; NSColor *col = [NSColor secondaryLabelColor]; NSString *sym = @"circle";
    switch (v.state) {
        case Waiting: break;
        case Working: sym = @"hourglass"; break;
        case Ok: sym = @"checkmark.circle.fill"; col = [NSColor systemGreenColor]; break;
        case Warning: case Skipped: sym = @"exclamationmark.triangle.fill"; col = [NSColor systemOrangeColor]; break;
        case Error: case NoJpeg: sym = @"xmark.octagon.fill"; col = [NSColor systemRedColor]; break;
    }
    if ([c.identifier isEqualToString:@"state"]) {
        NSImageView *i = [NSImageView imageViewWithImage:[NSImage imageWithSystemSymbolName:sym accessibilityDescription:v.text]];
        i.contentTintColor = col; return i;
    }
    BOOL isName = [c.identifier isEqualToString:@"file"];
    NSTextField *l = [NSTextField labelWithString:isName ? v.url.lastPathComponent : (v.text ? v.text : @"")];
    l.lineBreakMode = NSLineBreakByTruncatingTail; l.toolTip = v.details;
    if (!isName && v.state != Ok) l.textColor = col;
    return l;
}
- (void)tableViewSelectionDidChange:(NSNotification *)n {
    NSInteger r = self.table.selectedRow;
    self.detailsView.string = r >= 0 && r < (NSInteger)self.items.count ? self.items[(NSUInteger)r].details : @"";
}

// ---------------------------------------------------------------- window and menus
static NSScrollView *scroller(NSView *inside, NSRect r) {
    NSScrollView *s = [[NSScrollView alloc] initWithFrame:r];
    s.hasVerticalScroller = YES; s.borderType = NSBezelBorder; s.documentView = inside; return s;
}
- (NSButton *)button:(NSString *)t action:(SEL)a x:(CGFloat)x y:(CGFloat)y width:(CGFloat)w mask:(NSUInteger)m {
    NSButton *b = [NSButton buttonWithTitle:t target:self action:a]; b.frame = NSMakeRect(x, y, w, 30); b.autoresizingMask = m;
    [self.window.contentView addSubview:b]; return b;
}
- (void)buildWindow {
    const CGFloat L = 720, A = 640, M = 16;
    self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, L, A)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    self.window.title = @"TZ8 Converter"; self.window.releasedWhenClosed = NO; self.window.minSize = NSMakeSize(640, 560);
    Background *v = [[Background alloc] initWithFrame:NSMakeRect(0, 0, L, A)]; v.app = self; self.window.contentView = v;
    [v registerForDraggedTypes:@[NSPasteboardTypeFileURL]];

    self.dropZone = [[DropZone alloc] initWithFrame:NSMakeRect(M, A - M - 84, L - 2 * M, 84)];
    self.dropZone.app = self; self.dropZone.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin; v.dropZone = self.dropZone; [v addSubview:self.dropZone];
    NSTextField *t1 = [NSTextField labelWithString:@"Drop .TZR files or the DCIM folder here"];
    t1.font = [NSFont boldSystemFontOfSize:14]; t1.alignment = NSTextAlignmentCenter;
    t1.frame = NSMakeRect(10, 42, L - 2 * M - 20, 20); t1.autoresizingMask = NSViewWidthSizable; [self.dropZone addSubview:t1];
    NSTextField *t2 = [NSTextField labelWithString:@"or click to choose them. Keep the JPEG files next to them: date, exposure and white balance come from there."];
    t2.font = [NSFont systemFontOfSize:11]; t2.textColor = [NSColor secondaryLabelColor]; t2.alignment = NSTextAlignmentCenter;
    t2.frame = NSMakeRect(10, 22, L - 2 * M - 20, 16); t2.autoresizingMask = NSViewWidthSizable; [self.dropZone addSubview:t2];

    self.table = [[NSTableView alloc] initWithFrame:NSZeroRect];
    NSArray *cols = @[@[@"state", @"", @26], @[@"file", @"File", @130], @[@"result", @"Result", @480]];
    for (NSArray *c in cols) {
        NSTableColumn *k = [[NSTableColumn alloc] initWithIdentifier:c[0]]; k.title = c[1]; k.width = [c[2] doubleValue]; k.editable = NO;
        [self.table addTableColumn:k];
    }
    self.table.rowHeight = 22; self.table.usesAlternatingRowBackgroundColors = YES; self.table.allowsMultipleSelection = NO;
    self.table.columnAutoresizingStyle = NSTableViewLastColumnOnlyAutoresizingStyle;
    self.table.dataSource = self; self.table.delegate = self;
    NSScrollView *s = scroller(self.table, NSMakeRect(M, 310, L - 2 * M, A - M - 84 - 10 - 310));
    s.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable; [v addSubview:s];

    self.detailsView = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, L - 2 * M - 4, 90)];
    self.detailsView.editable = NO; self.detailsView.font = [NSFont userFixedPitchFontOfSize:11]; self.detailsView.autoresizingMask = NSViewWidthSizable;
    s = scroller(self.detailsView, NSMakeRect(M, 210, L - 2 * M, 92)); s.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin; [v addSubview:s];

    self.addButton = [self button:@"Add…" action:@selector(chooseFiles:) x:M - 5 y:174 width:110 mask:NSViewMaxXMargin | NSViewMaxYMargin];
    self.clearButton = [self button:@"Clear List" action:@selector(clearList:) x:M + 103 y:174 width:130 mask:NSViewMaxXMargin | NSViewMaxYMargin];

    self.nextTo = [NSButton radioButtonWithTitle:@"Save each DNG next to its .TZR" target:self action:@selector(changeDestination:)];
    self.elsewhere = [NSButton radioButtonWithTitle:@"Save all DNG files in:" target:self action:@selector(changeDestination:)];
    self.nextTo.state = NSControlStateValueOn;
    self.nextTo.frame = NSMakeRect(M, 146, 330, 20); self.elsewhere.frame = NSMakeRect(M, 120, 160, 20);
    self.pathField = [NSTextField labelWithString:@"no folder chosen"]; self.pathField.textColor = [NSColor secondaryLabelColor];
    self.pathField.lineBreakMode = NSLineBreakByTruncatingMiddle;
    self.pathField.frame = NSMakeRect(M + 164, 121, L - 2 * M - 164 - 110, 18); self.pathField.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    self.choose = [self button:@"Choose…" action:@selector(chooseFolder:) x:L - M - 95 y:114 width:100 mask:NSViewMinXMargin | NSViewMaxYMargin];

    NSTextField *cl = [NSTextField labelWithString:@"Compression:"]; cl.alignment = NSTextAlignmentRight;
    cl.frame = NSMakeRect(L - M - 260, 150, 95, 18); cl.autoresizingMask = NSViewMinXMargin | NSViewMaxYMargin; [v addSubview:cl];
    self.compression = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(L - M - 160, 145, 165, 26) pullsDown:NO];
    [self.compression addItemsWithTitles:@[@"None", @"Lossless"]];
    self.compression.toolTip = @"Lossless: about half the size, same pixels. None: the most compatible.";
    id saved = [[NSUserDefaults standardUserDefaults] objectForKey:@"compression"];
    [self.compression selectItemAtIndex:(saved && [saved integerValue] == 0) ? 0 : 1];   // Lossless unless None was chosen
    self.compression.autoresizingMask = NSViewMinXMargin | NSViewMaxYMargin; [v addSubview:self.compression];

    self.overwrite = [NSButton checkboxWithTitle:@"Overwrite existing DNG files" target:nil action:NULL];
    self.repair = [NSButton checkboxWithTitle:@"Fix shifted columns, missing rows and defective pixels" target:nil action:NULL];
    self.overwrite.state = self.repair.state = NSControlStateValueOn;
    self.overwrite.frame = NSMakeRect(M, 88, 240, 20); self.repair.frame = NSMakeRect(M + 250, 88, 420, 20);
    for (NSView *k in @[self.nextTo, self.elsewhere, self.pathField, self.overwrite, self.repair]) {
        if (k != self.pathField) k.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
        [v addSubview:k]; }

    self.bar = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(M, 50, L - 2 * M - 270, 20)];
    self.bar.indeterminate = NO; self.bar.minValue = 0; self.bar.maxValue = 1; self.bar.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    [v addSubview:self.bar];
    self.showButton = [self button:@"Show in Finder" action:@selector(showInFinder:) x:L - M - 260 y:44 width:150 mask:NSViewMinXMargin | NSViewMaxYMargin];
    self.convertButton = [self button:@"Convert" action:@selector(convert:) x:L - M - 105 y:44 width:110 mask:NSViewMinXMargin | NSViewMaxYMargin];
    self.convertButton.keyEquivalent = @"\r";
    self.summary = [NSTextField labelWithString:@"Ready."]; self.summary.font = [NSFont systemFontOfSize:11];
    self.summary.textColor = [NSColor secondaryLabelColor]; self.summary.lineBreakMode = NSLineBreakByTruncatingTail;
    self.summary.frame = NSMakeRect(M, 18, L - 2 * M, 16); self.summary.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin; [v addSubview:self.summary];
    [self update]; [self.window center]; [self.window makeKeyAndOrderFront:nil];
}
- (NSMenu *)menu:(NSString *)title in:(NSMenu *)bar {
    NSMenuItem *i = [[NSMenuItem alloc] initWithTitle:title action:NULL keyEquivalent:@""]; NSMenu *m = [[NSMenu alloc] initWithTitle:title];
    [bar addItem:i]; i.submenu = m; return m;
}
- (void)buildMenus {
    NSMenu *b = [[NSMenu alloc] initWithTitle:@""], *m = [self menu:@"TZ8 Converter" in:b];
    [m addItemWithTitle:@"About TZ8 Converter" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
    [m addItem:[NSMenuItem separatorItem]];
    [m addItemWithTitle:@"Hide TZ8 Converter" action:@selector(hide:) keyEquivalent:@"h"];
    [m addItemWithTitle:@"Quit TZ8 Converter" action:@selector(terminate:) keyEquivalent:@"q"];
    m = [self menu:@"File" in:b];
    [m addItemWithTitle:@"Add…" action:@selector(chooseFiles:) keyEquivalent:@"o"].target = self;
    [m addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"];
    m = [self menu:@"Edit" in:b];
    [m addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [m addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
    [NSApplication sharedApplication].mainMenu = b;
}
- (void)applicationWillFinishLaunching:(NSNotification *)n {
    self.items = [NSMutableArray array]; [self buildMenus]; [self buildWindow];
}
- (void)applicationDidFinishLaunching:(NSNotification *)n { [[NSApplication sharedApplication] activateIgnoringOtherApps:YES]; }
- (void)application:(NSApplication *)a openURLs:(NSArray<NSURL *> *)u { [self addURLs:u]; }     // files dropped on the icon or "Open With"
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)a { return !self.busy; }
- (BOOL)applicationShouldHandleReopen:(NSApplication *)a hasVisibleWindows:(BOOL)visible { [self.window makeKeyAndOrderFront:nil]; return YES; }
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)a {
    if (!self.busy) return NSTerminateNow;
    self.summary.stringValue = @"Conversion in progress: wait until it is over before quitting."; return NSTerminateCancel;
}
@end

int main(void) {
    @autoreleasepool {
        NSApplication *a = [NSApplication sharedApplication]; static App *d; d = [[App alloc] init];
        [a setActivationPolicy:NSApplicationActivationPolicyRegular]; a.delegate = d; [a run];
    }
    return 0;
}
