//
//  ItsycalWindow.m
//  Itsycal
//
//  Created by Sanjay Madan on 12/14/14.
//  Copyright (c) 2014 mowglii.com. All rights reserved.
//

#import "ItsycalWindow.h"
#import <QuartzCore/QuartzCore.h>
#import "Themer.h"

static const CGFloat kMinimumSpaceBetweenWindowAndScreenEdge = 10;
static const CGFloat kTopGap = 4;
static const CGFloat kVerticalPadding = 11;

@interface ItsycalWindowFrameView : NSView
@end

#pragma mark -
#pragma mark ItsycalWindow

// =========================================================================
// ItsycalWindow
// =========================================================================

@implementation ItsycalWindow

- (id)init
{
    self = [super initWithContentRect:NSZeroRect styleMask:NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
    if (self) {
        [self setBackgroundColor:[NSColor clearColor]];
        [self setOpaque:NO];
        [self setHasShadow:NO];
        [self setLevel:NSMainMenuWindowLevel];
        [self setMovableByWindowBackground:NO];
        [self setCollectionBehavior:NSWindowCollectionBehaviorMoveToActiveSpace];
        // Fade out when -[NSWindow orderOut:] is called.
        [self setAnimationBehavior:NSWindowAnimationBehaviorUtilityWindow];
        // The frame view draws the window. Its safe area excludes the
        // border and padding, so views placed in the window should be
        // constrained to its safeAreaLayoutGuide.
        [self setContentView:[ItsycalWindowFrameView new]];
    }
    return self;
}

- (void)orderOut:(id)sender
{
    for (NSWindow *child in [self.childWindows copy]) [child close];
    [super orderOut:sender];
}

- (BOOL)canBecomeMainWindow
{
    return NO;
}

- (BOOL)canBecomeKeyWindow
{
    return YES;
}

- (void)sendEvent:(NSEvent *)event
{
    // When Itsycal is pinned and the user clicks in another app,
    // our window resigns key. AppKit then uses the next click in
    // our window to make it key and swallows that click unless the
    // view under it accepts first mouse. Become key first so the
    // click goes through to whatever view the user clicked.
    if (event.type == NSEventTypeLeftMouseDown && !self.isKeyWindow) {
        [self makeKeyWindow];
    }
    [super sendEvent:event];
}

- (void)positionRelativeToRect:(NSRect)rect screenMaxX:(CGFloat)screenMaxX
{
    // Calculate window's top left point.
    // First, center window under status item.
    CGFloat w = NSWidth(self.frame);
    CGFloat x = roundf(NSMidX(rect) - w / 2);
    CGFloat y = NSMinY(rect) - 2;
    
    // If the calculated x position puts the window too
    // far to the right, shift the window left.
    if (x + w + kMinimumSpaceBetweenWindowAndScreenEdge > screenMaxX) {
        x = screenMaxX - w - kMinimumSpaceBetweenWindowAndScreenEdge;
    }

    [self setFrameTopLeftPoint:NSMakePoint(x, y)];
}

@end

#pragma mark -
#pragma mark ItsycalWindowFrameView

// =========================================================================
// ItsycalWindowFrameView
// =========================================================================

@implementation ItsycalWindowFrameView

- (instancetype)initWithFrame:(NSRect)frameRect
{
    self = [super initWithFrame:frameRect];
    if (self) {
        // 1pt border on every side, plus the 1pt drop shadow on the right and bottom.
        self.additionalSafeAreaInsets = NSEdgeInsetsMake(kTopGap + kVerticalPadding, 1, kVerticalPadding + 2, 2);
    }
    return self;
}

- (void)drawRect:(NSRect)dirtyRect
{
    NSRect body = self.bounds;
    body.size.height -= kTopGap;
    RetroDrawBox(body, Theme.mainBackgroundColor, NO);
}

@end
