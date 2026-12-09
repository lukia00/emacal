//
//  Created by Sanjay Madan on 10/3/26.
//  Copyright © 2026 mowglii.com. All rights reserved.
//

#import "MoPopover.h"
#import "Themer.h"

static const CGFloat kGap = 4;
// Content inset inside the box: 1pt border, plus the 1pt shadow on the right and bottom.
static const NSEdgeInsets kInset = {1, 1, 2, 2};

@interface MoPopoverPanel : NSPanel
@end

@implementation MoPopoverPanel
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return NO; }
- (void)cancelOperation:(id)sender { [self close]; }
@end

@interface MoPopoverFrameView : NSView
@end

@implementation MoPopoverFrameView
- (void)drawRect:(NSRect)dirtyRect
{
    RetroDrawBox(self.bounds, Theme.mainBackgroundColor, self.isFlipped);
}
@end

@implementation MoPopover
{
    MoPopoverPanel *_panel;
    NSWindow *_parent;
    NSRect _anchor; // in screen coordinates
    NSRectEdge _edge;
    id _localMonitor, _globalMonitor;
    MoPopover *_keepAlive; // like NSPopover, stay alive while shown even if no one else holds us
}

- (void)setContentViewController:(NSViewController *)vc
{
    _contentViewController = vc;
    if (_panel) [self installContent];
}

- (NSSize)preferredSize
{
    NSSize s = _contentViewController.preferredContentSize;
    if (s.width <= 0 || s.height <= 0) s = _contentViewController.view.frame.size;
    if (s.width <= 0 || s.height <= 0) s = _contentViewController.view.fittingSize;
    return s;
}

- (void)installContent
{
    NSView *frame = _panel.contentView;
    for (NSView *v in [frame.subviews copy]) [v removeFromSuperview];
    NSView *content = _contentViewController.view;
    content.translatesAutoresizingMaskIntoConstraints = YES;
    content.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [frame addSubview:content];
    _contentSize = [self preferredSize];
    [self layout];
}

- (void)layout
{
    NSSize size = NSMakeSize(_contentSize.width + kInset.left + kInset.right, _contentSize.height + kInset.top + kInset.bottom);
    NSRect screen = (_parent.screen ?: NSScreen.mainScreen).visibleFrame;
    NSRect r = NSMakeRect(0, 0, size.width, size.height);
    switch (_edge) {
        case NSRectEdgeMinX:
            r.origin.x = NSMinX(_anchor) - kGap - size.width;
            if (NSMinX(r) < NSMinX(screen)) r.origin.x = NSMaxX(_anchor) + kGap;
            r.origin.y = NSMidY(_anchor) - size.height / 2;
            break;
        case NSRectEdgeMaxX:
            r.origin.x = NSMaxX(_anchor) + kGap;
            if (NSMaxX(r) > NSMaxX(screen)) r.origin.x = NSMinX(_anchor) - kGap - size.width;
            r.origin.y = NSMidY(_anchor) - size.height / 2;
            break;
        case NSRectEdgeMaxY:
            r.origin.x = NSMidX(_anchor) - size.width / 2;
            r.origin.y = NSMaxY(_anchor) + kGap;
            break;
        default: // NSRectEdgeMinY
            r.origin.x = NSMidX(_anchor) - size.width / 2;
            r.origin.y = NSMinY(_anchor) - kGap - size.height;
            break;
    }
    r.origin.x = MAX(NSMinX(screen) + 4, MIN(NSMinX(r), NSMaxX(screen) - size.width - 4));
    r.origin.y = MAX(NSMinY(screen) + 4, MIN(NSMinY(r), NSMaxY(screen) - size.height - 4));
    [_panel setFrame:NSIntegralRect(r) display:NO];
    _panel.contentView.frame = NSMakeRect(0, 0, NSWidth(_panel.frame), NSHeight(_panel.frame));
    [_panel.contentView setNeedsDisplay:YES];
    _contentViewController.view.frame = NSMakeRect(kInset.left, kInset.bottom, _contentSize.width, _contentSize.height);
}

- (void)setContentSize:(NSSize)contentSize
{
    _contentSize = contentSize;
    if (_panel) [self layout];
}

- (BOOL)isShown
{
    return _panel.isVisible;
}

- (void)showRelativeToRect:(NSRect)positioningRect ofView:(NSView *)positioningView preferredEdge:(NSRectEdge)preferredEdge
{
    NSWindow *parent = positioningView.window;
    if (!parent || !_contentViewController) return;
    if (NSIsEmptyRect(positioningRect)) positioningRect = positioningView.bounds;
    _anchor = [parent convertRectToScreen:[positioningView convertRect:positioningRect toView:nil]];
    _edge = preferredEdge;

    if (!_panel) {
        _panel = [[MoPopoverPanel alloc] initWithContentRect:NSZeroRect styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
        _panel.releasedWhenClosed = NO;
        _panel.opaque = NO;
        _panel.backgroundColor = NSColor.clearColor;
        _panel.hasShadow = NO;
        _panel.hidesOnDeactivate = NO;
        _panel.contentView = [MoPopoverFrameView new];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(panelWillClose:) name:NSWindowWillCloseNotification object:_panel];
    }
    if (_parent != parent) {
        [_parent removeChildWindow:_panel];
        _parent = parent;
    }
    _panel.level = parent.level;
    if (_contentViewController.view.superview != _panel.contentView) [self installContent];
    else { _contentSize = [self preferredSize]; [self layout]; }

    BOOL wasShown = _panel.isVisible;
    if (!_panel.parentWindow) [parent addChildWindow:_panel ordered:NSWindowAbove];
    [_panel makeKeyAndOrderFront:nil];
    if (!wasShown) [self installMonitors];
    _keepAlive = self;
}

- (void)installMonitors
{
    if (_behavior != NSPopoverBehaviorTransient || _localMonitor) return;
    __weak MoPopover *weakSelf = self;
    NSEventMask mask = NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown;
    _localMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:mask handler:^NSEvent *(NSEvent *event) {
        MoPopover *strongSelf = weakSelf;
        if (strongSelf && event.window != strongSelf->_panel) [strongSelf close];
        return event;
    }];
    _globalMonitor = [NSEvent addGlobalMonitorForEventsMatchingMask:mask handler:^(NSEvent *event) {
        [weakSelf close];
    }];
}

- (void)removeMonitors
{
    if (_localMonitor) [NSEvent removeMonitor:_localMonitor];
    if (_globalMonitor) [NSEvent removeMonitor:_globalMonitor];
    _localMonitor = _globalMonitor = nil;
}

- (void)close
{
    if (_panel.isVisible) [_panel close];
}

// Every way of closing ends here: -close, esc, or the parent closing its children.
- (void)panelWillClose:(NSNotification *)note
{
    [self removeMonitors];
    NSWindow *parent = _panel.parentWindow;
    [parent removeChildWindow:_panel];
    if (parent.isVisible) [parent makeKeyWindow];
    if ([self.delegate respondsToSelector:@selector(popoverDidClose:)]) {
        [self.delegate popoverDidClose:[NSNotification notificationWithName:NSPopoverDidCloseNotification object:self]];
    }
    _keepAlive = nil;
}

- (void)dealloc
{
    [self removeMonitors];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_parent removeChildWindow:_panel];
    [_panel orderOut:nil];
}

@end
