//
//  Created by Sanjay Madan on 10/3/26.
//  Copyright © 2026 mowglii.com. All rights reserved.
//

#import <Cocoa/Cocoa.h>

// A popover drawn as emacal's retro box (square, 1pt border, purple
// drop shadow, no arrow) instead of NSPopover's rounded bubble. It is a
// child window of the window it's shown from and offers the subset of
// NSPopover's API that emacal uses.

@interface MoPopover : NSObject

@property (nonatomic, strong) NSViewController *contentViewController;
@property (nonatomic) NSPopoverBehavior behavior;
@property (nonatomic) BOOL animates;           // ignored; kept for NSPopover parity
@property (nonatomic) BOOL hasFullSizeContent; // ignored; content always fills the box
@property (nonatomic, weak) id<NSPopoverDelegate> delegate;
@property (nonatomic) NSSize contentSize;
@property (nonatomic, readonly, getter=isShown) BOOL shown;

- (void)showRelativeToRect:(NSRect)positioningRect ofView:(NSView *)positioningView preferredEdge:(NSRectEdge)preferredEdge;
- (void)close;

@end
