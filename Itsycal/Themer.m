//
//  Created by Sanjay Madan on 6/12/17.
//  Copyright © 2017 mowglii.com. All rights reserved.
//

#import "Themer.h"
#import "Itsycal.h"
#import "MoUtils.h"

// NSUserDefaults key
NSString * const kThemePreference = @"ThemePreference";

// Returns a color that resolves to light in Light Mode
// and dark in Dark Mode.
static NSColor *LightDarkColor(NSColor *light, NSColor *dark)
{
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        BOOL isDark = [appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] == NSAppearanceNameDarkAqua;
        return isDark ? dark : light;
    }];
}

@implementation Themer

Themer *Theme = nil;

+ (instancetype)shared
{
    static Themer *shared;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[Themer alloc] init];
        Theme = shared;
    });
    return shared;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _themePreference = [[NSUserDefaults standardUserDefaults] integerForKey:kThemePreference];
        [self adjustAppAppearanceForThemePreference];
    }
    return self;
}

- (void)setThemePreference:(ThemePreference)themePref {
    // Validate themePref before setting ivar.
    _themePreference = (themePref < 0 || themePref > 2) ? 0 : themePref;
    [self adjustAppAppearanceForThemePreference];
}

- (void)adjustAppAppearanceForThemePreference {
    switch (_themePreference) {
        case ThemePreferenceSystem:
            NSApp.appearance = nil;
            break;
        case ThemePreferenceDark:
            NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
            break;
        case ThemePreferenceLight:
        default:
            NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    }
}

- (NSColor *)agendaDayTextColor {
    return NSColor.secondaryLabelColor;
}

- (NSColor *)agendaDividerColor {
    return NSColor.separatorColor;
}

- (NSColor *)agendaDOWTextColor {
    return [self monthTextColor];
}

- (NSColor *)agendaEventDateTextColor {
    return NSColor.secondaryLabelColor;
}

- (NSColor *)agendaEventTextColor {
    return [self monthTextColor];
}

- (NSColor *)agendaHoverColor {
    return [self highlightedDOWBackgroundColor];
}

- (NSColor *)buttonTintColor {
    return LightDarkColor([NSColor colorWithWhite:0.45 alpha:1], [NSColor colorWithWhite:0.55 alpha:1]);
}

- (NSColor *)currentMonthOutlineColor {
    return LightDarkColor(NSColor.labelColor, NSColor.secondaryLabelColor);
}

- (NSColor *)currentMonthTextColor {
    return NSColor.labelColor;
}

- (NSColor *)DOWTextColor {
    return NSColor.labelColor;
}

- (NSColor *)highlightedDOWBackgroundColor {
    return NSColor.secondarySystemFillColor;
}

- (NSColor *)highlightedDOWTextColor {
    return NSColor.secondaryLabelColor;
}

- (NSColor *)hoveredCellColor {
    return NSColor.tertiaryLabelColor;
}

- (NSColor *)mainBackgroundColor {
    // windowBackgroundColor is white in Light Mode. In Dark
    // Mode, use a gray halfway between windowBackgroundColor
    // (0.118) and underPageBackgroundColor (0.157).
    return LightDarkColor(NSColor.windowBackgroundColor, [NSColor colorWithWhite:0.137 alpha:1]);
}

- (NSColor *)monthTextColor {
    return NSColor.labelColor;
}

- (NSColor *)noncurrentMonthTextColor {
    return NSColor.tertiaryLabelColor;
}

- (NSColor *)pendingBackgroundColor {
    return NSColor.secondarySystemFillColor;
}

- (NSColor *)resizeHandleBackgroundColor {
    return [self highlightedDOWBackgroundColor];
}

- (NSColor *)resizeHandleForegroundColor {
    return NSColor.secondaryLabelColor;
}

- (NSColor *)selectedCellColor {
    return [self currentMonthOutlineColor];
}

- (NSColor *)todayCellColor {
    return RetroAccent();
}

- (NSColor *)tooltipBackgroundColor {
    return LightDarkColor (NSColor.windowBackgroundColor, [NSColor colorWithWhite:0.17 alpha:1]);
}

- (NSColor *)weekTextColor {
    return NSColor.secondaryLabelColor;
}

@end

NSFont *RetroFont(CGFloat size, BOOL bold)
{
    NSFont *font = [NSFont fontWithName:@"Geneva" size:size] ?: [NSFont systemFontOfSize:size];
    return bold ? [NSFontManager.sharedFontManager convertFont:font toHaveTrait:NSBoldFontMask] : font;
}

NSColor *RetroAccent(void)
{
    static NSColor *color;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        color = [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
            BOOL dark = [appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] == NSAppearanceNameDarkAqua;
            return dark ? [NSColor colorWithSRGBRed:0xB7/255.0 green:0x9B/255.0 blue:0xE0/255.0 alpha:1]
                        : [NSColor colorWithSRGBRed:0x7E/255.0 green:0x55/255.0 blue:0xB3/255.0 alpha:1];
        }];
    });
    return color;
}

void RetroDrawBox(NSRect rect, NSColor *fill, BOOL flipped)
{
    rect = NSIntegralRect(rect);
    CGFloat w = NSWidth(rect), h = NSHeight(rect), x = NSMinX(rect), y = NSMinY(rect);
    NSRect box = flipped ? NSMakeRect(x, y, w - 1, h - 1) : NSMakeRect(x, y + 1, w - 1, h - 1);
    [RetroAccent() set];
    NSRectFill(flipped ? NSMakeRect(x + 1, y + h - 1, w - 1, 1) : NSMakeRect(x + 1, y, w - 1, 1));
    NSRectFill(flipped ? NSMakeRect(x + w - 1, y + 1, 1, h - 1) : NSMakeRect(x + w - 1, y, 1, h - 1));
    if (fill) { [fill set]; NSRectFill(box); }
    [NSColor.labelColor set];
    NSFrameRectWithWidth(box, 1);
}

NSColor *ColorFromHex(NSString *hex)
{
    hex = [hex stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if ([hex hasPrefix:@"#"]) hex = [hex substringFromIndex:1];
    if (hex.length != 6) return nil;
    if ([hex rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"].invertedSet].location != NSNotFound) return nil;
    unsigned int rgb = 0;
    [[NSScanner scannerWithString:hex] scanHexInt:&rgb];
    return [NSColor colorWithSRGBRed:((rgb >> 16) & 0xFF) / 255.0 green:((rgb >> 8) & 0xFF) / 255.0 blue:(rgb & 0xFF) / 255.0 alpha:1];
}

NSString *HexFromColor(NSColor *color)
{
    NSColor *c = [color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    if (!c) return @"#FFFFFF";
    return [NSString stringWithFormat:@"#%02X%02X%02X",
            (int)lround(c.redComponent * 255), (int)lround(c.greenComponent * 255), (int)lround(c.blueComponent * 255)];
}
