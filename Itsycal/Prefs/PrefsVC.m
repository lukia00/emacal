//
//  Created by Sanjay Madan on 1/29/17.
//  Copyright © 2017 mowglii.com. All rights reserved.
//

#import "PrefsVC.h"
#import "Itsycal.h"
#import "Themer.h"
#import "EventCenter.h"
#import "MoLoginItem.h"
#import "MoCalendar.h"

static const CGFloat kWidth = 360, kMargin = 20, kLabelWidth = 84;

static NSImage *PixelCheckImage(BOOL on)
{
    return [NSImage imageWithSize:NSMakeSize(19, 14) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [NSColor.labelColor set];
        NSFrameRectWithWidth(NSMakeRect(1, 1, 12, 12), 1);
        if (on) {
            [RetroAccent() set];
            NSRectFill(NSMakeRect(4, 4, 6, 6));
        }
        return YES;
    }];
}

static NSButton *PixelCheckbox(NSString *title, id target, SEL action)
{
    NSButton *b = [NSButton checkboxWithTitle:title target:target action:action];
    b.image = PixelCheckImage(NO);
    b.alternateImage = PixelCheckImage(YES);
    b.font = RetroFont(12.5, NO);
    return b;
}

static void BindToDefault(NSView *view, NSString *binding, NSString *key, NSDictionary *extra)
{
    NSMutableDictionary *options = [@{NSContinuouslyUpdatesValueBindingOption: @YES} mutableCopy];
    [options addEntriesFromDictionary:extra ?: @{}];
    [view bind:binding toObject:NSUserDefaultsController.sharedUserDefaultsController withKeyPath:[@"values." stringByAppendingString:key] options:options];
}

#pragma mark - Pixel toggle

// A square on/off box with a 1pt outline and a 1pt drop shadow.
@interface PixelToggle : NSButton
@property (nonatomic) CGFloat boxWidth;
@end

@implementation PixelToggle

+ (instancetype)toggleWithTitle:(NSString *)title width:(CGFloat)width target:(id)target action:(SEL)action
{
    PixelToggle *t = [self new];
    [t setButtonType:NSButtonTypePushOnPushOff];
    t.bordered = NO;
    t.title = title;
    t.boxWidth = width;
    t.target = target;
    t.action = action;
    t.focusRingType = NSFocusRingTypeNone;
    return t;
}

- (NSSize)intrinsicContentSize { return NSMakeSize(_boxWidth, 21); }

- (void)drawRect:(NSRect)dirtyRect
{
    NSRect b = self.bounds;
    NSRect box = NSMakeRect(0, 0, NSWidth(b) - 1, NSHeight(b) - 1);
    BOOL on = self.state == NSControlStateValueOn;
    [RetroAccent() set];
    NSRectFill(NSMakeRect(1, NSHeight(b) - 1, NSWidth(b) - 1, 1));
    NSRectFill(NSMakeRect(NSWidth(b) - 1, 1, 1, NSHeight(b) - 1));
    if (on) NSRectFill(box);
    else { [NSColor.textBackgroundColor set]; NSRectFill(box); }
    [NSColor.labelColor set];
    NSFrameRectWithWidth(box, 1);

    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
    ps.alignment = NSTextAlignmentCenter;
    NSDictionary *attrs = @{NSFontAttributeName: RetroFont(11, on),
                            NSForegroundColorAttributeName: on ? NSColor.textBackgroundColor : NSColor.labelColor,
                            NSParagraphStyleAttributeName: ps};
    NSSize size = [self.title sizeWithAttributes:attrs];
    [self.title drawInRect:NSMakeRect(0, floor((NSHeight(box) - size.height) / 2), NSWidth(box), size.height) withAttributes:attrs];
}

@end

#pragma mark - Pixel frame

// A box with a 1pt outline and a 1pt drop shadow; content sits inside the outline.
@interface PixelFrame : NSView
+ (instancetype)frameWithContent:(NSView *)content inset:(NSEdgeInsets)inset;
@end

@implementation PixelFrame

+ (instancetype)frameWithContent:(NSView *)content inset:(NSEdgeInsets)inset
{
    PixelFrame *f = [PixelFrame new];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [f addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [content.leadingAnchor constraintEqualToAnchor:f.leadingAnchor constant:1 + inset.left],
        [content.trailingAnchor constraintEqualToAnchor:f.trailingAnchor constant:-2 - inset.right],
        [content.topAnchor constraintEqualToAnchor:f.topAnchor constant:1 + inset.top],
        [content.bottomAnchor constraintEqualToAnchor:f.bottomAnchor constant:-2 - inset.bottom]]];
    return f;
}

- (BOOL)isFlipped { return YES; }

- (void)drawRect:(NSRect)dirtyRect
{
    NSRect b = self.bounds;
    NSRect box = NSMakeRect(0, 0, NSWidth(b) - 1, NSHeight(b) - 1);
    [RetroAccent() set];
    NSRectFill(NSMakeRect(1, NSHeight(b) - 1, NSWidth(b) - 1, 1));
    NSRectFill(NSMakeRect(NSWidth(b) - 1, 1, 1, NSHeight(b) - 1));
    [NSColor.textBackgroundColor set];
    NSRectFill(box);
    [NSColor.labelColor set];
    NSFrameRectWithWidth(box, 1);
}

@end

#pragma mark - Pixel popup

@interface PixelPopUp : NSPopUpButton
@end

@implementation PixelPopUp

- (NSDictionary *)titleAttributes
{
    return @{NSFontAttributeName: RetroFont(12, NO), NSForegroundColorAttributeName: self.enabled ? NSColor.labelColor : NSColor.disabledControlTextColor};
}

- (NSSize)intrinsicContentSize
{
    CGFloat w = 0;
    for (NSString *t in self.itemTitles) w = MAX(w, [t sizeWithAttributes:[self titleAttributes]].width);
    return NSMakeSize(ceil(w) + 34, 21);
}

- (void)drawRect:(NSRect)dirtyRect
{
    NSRect b = self.bounds;
    NSRect box = NSMakeRect(0, 0, NSWidth(b) - 1, NSHeight(b) - 1);
    [RetroAccent() set];
    NSRectFill(NSMakeRect(1, NSHeight(b) - 1, NSWidth(b) - 1, 1));
    NSRectFill(NSMakeRect(NSWidth(b) - 1, 1, 1, NSHeight(b) - 1));
    [NSColor.textBackgroundColor set];
    NSRectFill(box);
    [NSColor.labelColor set];
    NSFrameRectWithWidth(box, 1);
    NSString *title = self.titleOfSelectedItem ?: @"";
    NSSize size = [title sizeWithAttributes:[self titleAttributes]];
    [title drawAtPoint:NSMakePoint(8, floor((NSHeight(box) - size.height) / 2)) withAttributes:[self titleAttributes]];
    // Pixel down-arrow.
    CGFloat ax = NSWidth(box) - 15, ay = floor(NSHeight(box) / 2) - 1;
    for (NSInteger i = 0; i < 4; i++) NSRectFill(NSMakeRect(ax + i, ay + i, 7 - 2 * i, 1));
}

@end

#pragma mark - Section header

// ■ TITLE · · · · · · · ·
@interface SectionHeader : NSView
@property (nonatomic, copy) NSString *title;
@end

@implementation SectionHeader

- (BOOL)isFlipped { return YES; }
- (NSSize)intrinsicContentSize { return NSMakeSize(NSViewNoIntrinsicMetric, 14); }

- (void)drawRect:(NSRect)dirtyRect
{
    CGFloat mid = 7;
    [RetroAccent() set];
    NSRectFill(NSMakeRect(0, mid - 3, 6, 6));
    NSDictionary *attrs = @{NSFontAttributeName: RetroFont(10, YES),
                            NSForegroundColorAttributeName: RetroAccent(),
                            NSKernAttributeName: @1.5};
    NSString *text = self.title.uppercaseString;
    NSSize size = [text sizeWithAttributes:attrs];
    [text drawAtPoint:NSMakePoint(12, floor(mid - size.height / 2)) withAttributes:attrs];
    [NSColor.tertiaryLabelColor set];
    for (CGFloat x = ceil(12 + size.width + 8); x < NSWidth(self.bounds); x += 3) {
        NSRectFill(NSMakeRect(x, mid, 1, 1));
    }
}

@end

#pragma mark - Calendar list cells

@interface PrefsSourceCell : NSTableCellView
@end

@implementation PrefsSourceCell
- (instancetype)init
{
    self = [super init];
    if (self) {
        self.identifier = @"PrefsSourceCell";
        NSTextField *t = [NSTextField wrappingLabelWithString:@""];
        t.translatesAutoresizingMaskIntoConstraints = NO;
        t.font = RetroFont(11, YES);
        t.textColor = NSColor.secondaryLabelColor;
        [self addSubview:t];
        self.textField = t;
        [t.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:6].active = YES;
        [t.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-6].active = YES;
        [t.topAnchor constraintEqualToAnchor:self.topAnchor constant:6].active = YES;
    }
    return self;
}
@end

@interface PrefsCalendarCell : NSView
@property (nonatomic) NSButton *checkbox;
@end

@implementation PrefsCalendarCell
- (instancetype)init
{
    self = [super init];
    if (self) {
        self.identifier = @"PrefsCalendarCell";
        _checkbox = PixelCheckbox(@"", nil, nil);
        _checkbox.translatesAutoresizingMaskIntoConstraints = NO;
        _checkbox.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_checkbox];
        [_checkbox.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:6].active = YES;
        [_checkbox.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor constant:-6].active = YES;
        [_checkbox.centerYAnchor constraintEqualToAnchor:self.centerYAnchor].active = YES;
    }
    return self;
}
@end

#pragma mark - PrefsVC

@implementation PrefsVC
{
    NSButton *_login;
    PixelToggle *_light, *_dark;
    NSStackView *_dowRow;
    NSArray<PixelToggle *> *_dowToggles;
    NSPopUpButton *_weekStart;
    NSTableView *_calendarsTV;
    NSArray *_sourcesAndCalendars;
    NSArray<NSControl *> *_eventControls;
    NSPopUpButton *_orgFolder;
    NSTextField *_orgStatus;
    NSMutableDictionary<NSString *, NSArray *> *_colorRows; // key -> @[reset toggle, well, hex field]
}

- (NSView *)row:(NSString *)label control:(NSView *)control
{
    NSTextField *l = [NSTextField labelWithString:label];
    l.font = RetroFont(12.5, NO);
    [l.widthAnchor constraintEqualToConstant:kLabelWidth].active = YES;
    NSStackView *row = [NSStackView stackViewWithViews:@[l, control]];
    row.alignment = NSLayoutAttributeCenterY;
    row.spacing = 0;
    return row;
}

- (NSPopUpButton *)popupWithTitles:(NSArray<NSString *> *)titles
{
    PixelPopUp *p = [PixelPopUp new];
    [p addItemsWithTitles:titles];
    p.font = RetroFont(12, NO);
    return p;
}

- (void)loadView
{
    NSStackView *stack = [NSStackView new];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 8;
    stack.edgeInsets = NSEdgeInsetsMake(kMargin, kMargin, kMargin, kMargin);
    stack.translatesAutoresizingMaskIntoConstraints = NO;

    SectionHeader *(^header)(NSString *) = ^SectionHeader *(NSString *title) {
        SectionHeader *h = [SectionHeader new];
        h.title = title;
        [stack addArrangedSubview:h];
        [h.widthAnchor constraintEqualToConstant:kWidth - 2 * kMargin].active = YES;
        [stack setCustomSpacing:10 afterView:h];
        return h;
    };
    void (^gap)(void) = ^{ [stack setCustomSpacing:22 afterView:stack.arrangedSubviews.lastObject]; };

    // General
    header(@"General");
    _login = PixelCheckbox(NSLocalizedString(@"Launch at login", @""), self, @selector(launchAtLogin:));
    [stack addArrangedSubview:_login];
    NSButton *beep = PixelCheckbox(NSLocalizedString(@"Beep on the hour", @""), nil, nil);
    BindToDefault(beep, @"value", kBeepBeepOnTheHour, nil);
    [stack addArrangedSubview:beep];
    [stack setCustomSpacing:12 afterView:beep];

    _light = [PixelToggle toggleWithTitle:NSLocalizedString(@"Light", @"") width:62 target:self action:@selector(themeClicked:)];
    _dark  = [PixelToggle toggleWithTitle:NSLocalizedString(@"Dark", @"") width:62 target:self action:@selector(themeClicked:)];
    NSStackView *theme = [NSStackView stackViewWithViews:@[_light, _dark]];
    theme.spacing = 6;
    [stack addArrangedSubview:[self row:NSLocalizedString(@"Theme", @"") control:theme]];

    NSTextField *format = [NSTextField textFieldWithString:@""];
    format.font = RetroFont(12, NO);
    format.bezeled = NO;
    format.bordered = NO;
    format.drawsBackground = NO;
    format.focusRingType = NSFocusRingTypeNone;
    format.placeholderString = @"(w)MM-dd | HH:mm";
    format.usesSingleLineMode = YES;
    format.refusesFirstResponder = YES;
    PixelFrame *formatFrame = [PixelFrame frameWithContent:format inset:NSEdgeInsetsMake(3, 5, 3, 5)];
    [formatFrame.widthAnchor constraintEqualToConstant:kWidth - 2 * kMargin - kLabelWidth].active = YES;
    NSString *ph = format.placeholderString;
    BindToDefault(format, @"value", kClockFormat, @{NSNullPlaceholderBindingOption: ph, NSNoSelectionPlaceholderBindingOption: ph, NSMultipleValuesPlaceholderBindingOption: ph, NSNotApplicablePlaceholderBindingOption: ph});
    [stack addArrangedSubview:[self row:NSLocalizedString(@"Menu bar", @"") control:formatFrame]];
    [stack setCustomSpacing:4 afterView:stack.arrangedSubviews.lastObject];

    NSTextField *formatHelp = [NSTextField wrappingLabelWithString:NSLocalizedString(@"yyyy year · MM month · dd day · E weekday\nHH:mm 24-hour · h:mm a 12-hour · w week no.\nOther characters show as typed. Empty = no text.", @"")];
    formatHelp.font = RetroFont(10, NO);
    formatHelp.textColor = NSColor.secondaryLabelColor;
    formatHelp.selectable = NO;
    [formatHelp.widthAnchor constraintEqualToConstant:kWidth - 2 * kMargin - kLabelWidth].active = YES;
    NSView *helpIndent = [NSView new];
    [helpIndent.widthAnchor constraintEqualToConstant:kLabelWidth].active = YES;
    NSStackView *helpRow = [NSStackView stackViewWithViews:@[helpIndent, formatHelp]];
    helpRow.spacing = 0;
    helpRow.alignment = NSLayoutAttributeTop;
    [stack addArrangedSubview:helpRow];
    [stack setCustomSpacing:12 afterView:helpRow];

    NSStackView *textColor = [self colorRowForKey:kMenubarTextColor resetTitle:NSLocalizedString(@"Auto", @"")];
    PixelToggle *bold = [PixelToggle toggleWithTitle:NSLocalizedString(@"Bold", @"") width:44 target:nil action:nil];
    BindToDefault(bold, @"value", kMenubarTextBold, nil);
    [textColor addArrangedSubview:bold];
    [stack addArrangedSubview:[self row:NSLocalizedString(@"Text color", @"") control:textColor]];

    gap();

    // Calendar
    header(@"Calendar");
    _weekStart = [self popupWithTitles:@[NSLocalizedString(@"Sunday", @""), NSLocalizedString(@"Monday", @""),
                                         NSLocalizedString(@"Tuesday", @""), NSLocalizedString(@"Wednesday", @""),
                                         NSLocalizedString(@"Thursday", @""), NSLocalizedString(@"Friday", @""),
                                         NSLocalizedString(@"Saturday", @"")]];
    _weekStart.target = self;
    _weekStart.action = @selector(weekStartChanged:);
    [stack addArrangedSubview:[self row:NSLocalizedString(@"Week starts", @"") control:_weekStart]];

    NSDateFormatter *df = [NSDateFormatter new];
    NSMutableArray *dows = [NSMutableArray new];
    for (NSInteger i = 0; i < 7; i++) {
        PixelToggle *t = [PixelToggle toggleWithTitle:df.veryShortWeekdaySymbols[i] width:24 target:self action:@selector(highlightClicked:)];
        t.tag = i;
        [t setAccessibilityLabel:df.standaloneWeekdaySymbols[i]];
        [dows addObject:t];
    }
    _dowToggles = dows;
    _dowRow = [NSStackView new];
    _dowRow.spacing = 4;
    [stack addArrangedSubview:[self row:NSLocalizedString(@"Highlight", @"") control:_dowRow]];
    [stack setCustomSpacing:12 afterView:stack.arrangedSubviews.lastObject];

    NSButton *dots = PixelCheckbox(NSLocalizedString(@"Show event dots", @""), nil, nil);
    BindToDefault(dots, @"value", kShowEventDots, nil);
    [stack addArrangedSubview:dots];
    NSButton *weeks = PixelCheckbox(NSLocalizedString(@"Show week numbers", @""), nil, nil);
    BindToDefault(weeks, @"value", kShowWeeks, nil);
    [stack addArrangedSubview:weeks];
    gap();

    // Events
    header(@"Events");
    _calendarsTV = [NSTableView new];
    _calendarsTV.headerView = nil;
    _calendarsTV.allowsColumnResizing = NO;
    _calendarsTV.intercellSpacing = NSZeroSize;
    _calendarsTV.style = NSTableViewStylePlain;
    _calendarsTV.dataSource = self;
    _calendarsTV.delegate = self;
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"Calendars"];
    col.width = kWidth - 2 * kMargin - 3;
    [_calendarsTV addTableColumn:col];
    NSScrollView *tvScroll = [NSScrollView new];
    tvScroll.hasVerticalScroller = YES;
    tvScroll.autohidesScrollers = YES;
    tvScroll.borderType = NSNoBorder;
    tvScroll.drawsBackground = NO;
    tvScroll.documentView = _calendarsTV;
    _calendarsTV.backgroundColor = NSColor.clearColor;
    PixelFrame *tvFrame = [PixelFrame frameWithContent:tvScroll inset:NSEdgeInsetsMake(2, 0, 2, 0)];
    [tvFrame.widthAnchor constraintEqualToConstant:kWidth - 2 * kMargin].active = YES;
    [tvFrame.heightAnchor constraintEqualToConstant:118].active = YES;
    [stack addArrangedSubview:tvFrame];
    [stack setCustomSpacing:12 afterView:tvFrame];

    NSPopUpButton *days = [self popupWithTitles:@[NSLocalizedString(@"No events", @""), NSLocalizedString(@"1 day", @""),
                                                  NSLocalizedString(@"2 days", @""), NSLocalizedString(@"3 days", @""),
                                                  NSLocalizedString(@"4 days", @""), NSLocalizedString(@"5 days", @""),
                                                  NSLocalizedString(@"6 days", @""), NSLocalizedString(@"7 days", @""),
                                                  NSLocalizedString(@"14 days", @""), NSLocalizedString(@"31 days", @"")]];
    BindToDefault(days, @"selectedIndex", kShowEventDays, nil);
    [stack addArrangedSubview:[self row:NSLocalizedString(@"List shows", @"") control:days]];
    [stack setCustomSpacing:12 afterView:stack.arrangedSubviews.lastObject];

    NSButton *location = PixelCheckbox(NSLocalizedString(@"Show event location", @""), nil, nil);
    BindToDefault(location, @"value", kShowLocation, nil);
    [stack addArrangedSubview:location];
    NSButton *empty = PixelCheckbox(NSLocalizedString(@"Show days with no events", @""), nil, nil);
    BindToDefault(empty, @"value", kShowDaysWithNoEventsInAgenda, nil);
    [stack addArrangedSubview:empty];
    _eventControls = @[days, location, empty];
    gap();

    // Org
    header(@"Org");
    _orgFolder = [self popupWithTitles:@[@"", NSLocalizedString(@"Choose…", @"")]];
    _orgFolder.target = self;
    _orgFolder.action = @selector(orgFolderChanged:);
    ((NSPopUpButtonCell *)_orgFolder.cell).lineBreakMode = NSLineBreakByTruncatingMiddle;
    [_orgFolder.widthAnchor constraintLessThanOrEqualToConstant:kWidth - 2 * kMargin - kLabelWidth].active = YES;
    [stack addArrangedSubview:[self row:NSLocalizedString(@"Folder", @"") control:_orgFolder]];
    _orgStatus = [NSTextField wrappingLabelWithString:@""];
    _orgStatus.font = RetroFont(10, NO);
    _orgStatus.textColor = NSColor.systemRedColor;
    _orgStatus.selectable = NO;
    [_orgStatus.widthAnchor constraintEqualToConstant:kWidth - 2 * kMargin - kLabelWidth].active = YES;
    NSView *statusIndent = [NSView new];
    [statusIndent.widthAnchor constraintEqualToConstant:kLabelWidth].active = YES;
    NSStackView *statusRow = [NSStackView stackViewWithViews:@[statusIndent, _orgStatus]];
    statusRow.spacing = 0;
    [stack addArrangedSubview:statusRow];
    NSPopUpButton *openWith = [self popupWithTitles:@[NSLocalizedString(@"Default app", @""),
                                                      NSLocalizedString(@"Emacs in Terminal", @""),
                                                      NSLocalizedString(@"Emacs in Ghostty", @"")]];
    BindToDefault(openWith, @"selectedIndex", kOrgOpenWith, nil);
    [stack addArrangedSubview:[self row:NSLocalizedString(@"Open in", @"") control:openWith]];
    [stack addArrangedSubview:[self row:NSLocalizedString(@"Color", @"") control:[self colorRowForKey:kOrgColor resetTitle:NSLocalizedString(@"Pink", @"")]]];

    NSView *v = [NSView new];
    [v addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:v.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:v.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:v.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:v.bottomAnchor],
        [v.widthAnchor constraintEqualToConstant:kWidth]]];
    v.frame = NSMakeRect(0, 0, kWidth, stack.fittingSize.height);
    self.view = v;
    self.title = NSLocalizedString(@"Settings", @"");

    [self updateWeekStart];
}

- (void)viewWillAppear
{
    [super viewWillAppear];
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    _login.hidden = [defaults boolForKey:kDoNotCheckLoginItemStatus];
    _login.state = (!_login.hidden && MOIsLoginItemEnabled()) ? NSControlStateValueOn : NSControlStateValueOff;
    [self updateTheme];
    [self updateWeekStart];
    [self updateOrgFolder];
    for (NSString *key in _colorRows) [self updateColorRow:key];
    _sourcesAndCalendars = [self.ec sourcesAndCalendars];
    for (NSControl *c in _eventControls) c.enabled = self.ec.calendarAccessGranted;
    [_calendarsTV reloadData];
}

- (void)viewDidAppear
{
    [super viewDidAppear];
    [self.view.window makeFirstResponder:nil];
}

#pragma mark - Actions

- (void)launchAtLogin:(NSButton *)sender
{
    MOEnableLoginItem(sender.state == NSControlStateValueOn);
}

- (void)updateTheme
{
    ThemePreference pref = [NSUserDefaults.standardUserDefaults integerForKey:kThemePreference];
    BOOL dark = pref == ThemePreferenceDark;
    if (pref == ThemePreferenceSystem) {
        dark = [NSApp.effectiveAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] == NSAppearanceNameDarkAqua;
    }
    _light.state = dark ? NSControlStateValueOff : NSControlStateValueOn;
    _dark.state = dark ? NSControlStateValueOn : NSControlStateValueOff;
}

- (void)themeClicked:(PixelToggle *)sender
{
    ThemePreference pref = sender == _dark ? ThemePreferenceDark : ThemePreferenceLight;
    [NSUserDefaults.standardUserDefaults setInteger:pref forKey:kThemePreference];
    [self updateTheme];
}

// A color setting: a toggle for the default (which may be no color at
// all, as for Auto), a color well, and a #RRGGBB field.
- (NSStackView *)colorRowForKey:(NSString *)key resetTitle:(NSString *)resetTitle
{
    PixelToggle *reset = [PixelToggle toggleWithTitle:resetTitle width:52 target:self action:@selector(colorResetClicked:)];
    NSColorWell *well = [NSColorWell colorWellWithStyle:NSColorWellStyleMinimal];
    well.supportsAlpha = NO;
    well.target = self;
    well.action = @selector(colorWellChanged:);
    [well.widthAnchor constraintEqualToConstant:36].active = YES;
    [well.heightAnchor constraintEqualToConstant:20].active = YES;
    NSTextField *hex = [NSTextField textFieldWithString:@""];
    hex.font = RetroFont(12, NO);
    hex.bezeled = NO;
    hex.bordered = NO;
    hex.drawsBackground = NO;
    hex.focusRingType = NSFocusRingTypeNone;
    hex.placeholderString = @"#RRGGBB";
    hex.usesSingleLineMode = YES;
    hex.target = self;
    hex.action = @selector(colorHexChanged:);
    PixelFrame *hexFrame = [PixelFrame frameWithContent:hex inset:NSEdgeInsetsMake(3, 5, 3, 5)];
    [hexFrame.widthAnchor constraintEqualToConstant:80].active = YES;
    reset.identifier = well.identifier = hex.identifier = key;
    if (!_colorRows) _colorRows = [NSMutableDictionary new];
    _colorRows[key] = @[reset, well, hex];
    NSStackView *row = [NSStackView stackViewWithViews:@[reset, well, hexFrame]];
    row.spacing = 8;
    return row;
}

- (void)updateColorRow:(NSString *)key
{
    NSString *def = [NSUserDefaults.standardUserDefaults volatileDomainForName:NSRegistrationDomain][key];
    NSColor *defColor = ColorFromHex(def);
    NSColor *color = ColorFromHex([NSUserDefaults.standardUserDefaults stringForKey:key]);
    BOOL isDefault = !color || (defColor && [HexFromColor(color) isEqualToString:HexFromColor(defColor)]);
    PixelToggle *reset = _colorRows[key][0];
    NSColorWell *well = _colorRows[key][1];
    NSTextField *hex = _colorRows[key][2];
    reset.state = isDefault ? NSControlStateValueOn : NSControlStateValueOff;
    well.color = color ?: NSColor.labelColor;
    hex.stringValue = color ? HexFromColor(color) : @"";
}

- (void)colorResetClicked:(NSControl *)sender
{
    [NSUserDefaults.standardUserDefaults removeObjectForKey:sender.identifier];
    [self updateColorRow:sender.identifier];
}

- (void)colorWellChanged:(NSColorWell *)sender
{
    [NSUserDefaults.standardUserDefaults setObject:HexFromColor(sender.color) forKey:sender.identifier];
    [self updateColorRow:sender.identifier];
}

- (void)colorHexChanged:(NSTextField *)sender
{
    NSString *text = [sender.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    NSColor *color = ColorFromHex(text);
    if (color) [NSUserDefaults.standardUserDefaults setObject:HexFromColor(color) forKey:sender.identifier];
    else if (text.length == 0) [NSUserDefaults.standardUserDefaults removeObjectForKey:sender.identifier];
    [self updateColorRow:sender.identifier];
}

- (void)updateOrgFolder
{
    NSString *path = [NSUserDefaults.standardUserDefaults stringForKey:kOrgDirectory];
    NSMenuItem *item = [_orgFolder itemAtIndex:0];
    item.title = path.stringByAbbreviatingWithTildeInPath;
    item.image = nil;
    [_orgFolder selectItemAtIndex:0];

    NSString *status = nil;
    NSString *dir = path.stringByExpandingTildeInPath;
    BOOL isDir = NO;
    if (!OrgEmacsPath()) {
        status = NSLocalizedString(@"Emacs not found. Install it (brew install emacs) or set EmacalEmacsPath.", @"");
    }
    else if (![NSFileManager.defaultManager fileExistsAtPath:dir isDirectory:&isDir] || !isDir) {
        status = NSLocalizedString(@"This folder doesn't exist. Choose your Org folder.", @"");
    }
    else {
        NSArray *names = [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:NULL];
        NSUInteger orgCount = [names indexesOfObjectsPassingTest:^BOOL(NSString *name, NSUInteger i, BOOL *stop) {
            return [name.pathExtension isEqualToString:@"org"] && ![name hasPrefix:@"."];
        }].count;
        if (orgCount == 0) status = NSLocalizedString(@"No .org files directly in this folder.", @"");
    }
    _orgStatus.stringValue = status ?: @"";
    _orgStatus.superview.hidden = status == nil;
}

- (void)orgFolderChanged:(NSPopUpButton *)sender
{
    if (sender.indexOfSelectedItem != 1) return;
    [self updateOrgFolder];
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = NO;
    panel.canChooseDirectories = YES;
    panel.allowsMultipleSelection = NO;
    panel.directoryURL = [NSURL fileURLWithPath:[[NSUserDefaults.standardUserDefaults stringForKey:kOrgDirectory] stringByExpandingTildeInPath]];
    [panel beginSheetModalForWindow:self.view.window completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK) return;
        [NSUserDefaults.standardUserDefaults setObject:panel.URL.path.stringByAbbreviatingWithTildeInPath forKey:kOrgDirectory];
        [self updateOrgFolder];
    }];
}

- (void)updateWeekStart
{
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSInteger start = MAX(0, MIN(6, [defaults integerForKey:kWeekStartDOW]));
    DOWMask mask = [defaults integerForKey:kHighlightedDOWs];
    [_weekStart selectItemAtIndex:start];
    NSMutableArray *ordered = [NSMutableArray new];
    for (NSInteger i = 0; i < 7; i++) {
        PixelToggle *t = _dowToggles[(start + i) % 7];
        t.state = (mask & (1 << t.tag)) ? NSControlStateValueOn : NSControlStateValueOff;
        [ordered addObject:t];
    }
    [_dowRow setViews:ordered inGravity:NSStackViewGravityLeading];
}

- (void)weekStartChanged:(NSPopUpButton *)sender
{
    [NSUserDefaults.standardUserDefaults setInteger:sender.indexOfSelectedItem forKey:kWeekStartDOW];
    [self updateWeekStart];
}

- (void)highlightClicked:(PixelToggle *)sender
{
    DOWMask mask = DOWMaskNone;
    for (PixelToggle *t in _dowToggles) {
        if (t.state == NSControlStateValueOn) mask |= (1 << t.tag);
    }
    [NSUserDefaults.standardUserDefaults setInteger:mask forKey:kHighlightedDOWs];
}

- (void)calendarClicked:(NSButton *)checkbox
{
    CalendarInfo *info = _sourcesAndCalendars[checkbox.tag];
    [self.ec updateSelectedCalendarsForIdentifier:info.calendar.calendarIdentifier selected:checkbox.state == NSControlStateValueOn];
    _sourcesAndCalendars = [self.ec sourcesAndCalendars];
    [_calendarsTV reloadData];
}

#pragma mark - Calendar list

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
    return self.ec.calendarAccessGranted ? _sourcesAndCalendars.count : 1;
}

- (CGFloat)tableView:(NSTableView *)tableView heightOfRow:(NSInteger)row
{
    if (!self.ec.calendarAccessGranted) return 80;
    return [_sourcesAndCalendars[row] isKindOfClass:[NSString class]] ? 24 : 22;
}

- (BOOL)tableView:(NSTableView *)tableView shouldSelectRow:(NSInteger)row
{
    return NO;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    if (!self.ec.calendarAccessGranted || [_sourcesAndCalendars[row] isKindOfClass:[NSString class]]) {
        PrefsSourceCell *cell = [tableView makeViewWithIdentifier:@"PrefsSourceCell" owner:self] ?: [PrefsSourceCell new];
        cell.textField.stringValue = self.ec.calendarAccessGranted
            ? [_sourcesAndCalendars[row] uppercaseString]
            : NSLocalizedString(@"Calendar access denied. Allow it in System Settings › Privacy & Security › Calendars.", @"");
        return cell;
    }
    CalendarInfo *info = _sourcesAndCalendars[row];
    PrefsCalendarCell *cell = [tableView makeViewWithIdentifier:@"PrefsCalendarCell" owner:self] ?: [PrefsCalendarCell new];
    cell.checkbox.target = self;
    cell.checkbox.action = @selector(calendarClicked:);
    cell.checkbox.tag = row;
    cell.checkbox.state = info.selected ? NSControlStateValueOn : NSControlStateValueOff;
    cell.checkbox.attributedTitle = [[NSAttributedString alloc] initWithString:info.calendar.title attributes:@{
        NSForegroundColorAttributeName: info.calendar.color ?: NSColor.labelColor,
        NSFontAttributeName: RetroFont(12, YES)}];
    return cell;
}

@end
