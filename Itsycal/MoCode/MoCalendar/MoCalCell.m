//
//  MoCalCell.m
//
//
//  Created by Sanjay Madan on 12/3/14.
//  Copyright (c) 2014 mowglii.com. All rights reserved.
//

#import "MoCalCell.h"
#import "Themer.h"
#import "Sizer.h"

@implementation MoCalCell
{
    NSLayoutConstraint *_textFieldVerticalSpace;
}

- (instancetype)init
{
    CGFloat sz = SizePref.cellSize;
    self = [super initWithFrame:NSMakeRect(0, 0, sz, sz)];
    if (self) {
        _textField = [NSTextField labelWithString:@""];
        [_textField setFont:RetroFont(SizePref.fontSize, NO)];
        [_textField setTextColor:[NSColor blackColor]];
        [_textField setAlignment:NSTextAlignmentCenter];
        [_textField setTranslatesAutoresizingMaskIntoConstraints:NO];

        [self addSubview:_textField];

        [self addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|[_textField]|" options:0 metrics:nil views:NSDictionaryOfVariableBindings(_textField)]];
        
        _textFieldVerticalSpace = [NSLayoutConstraint constraintWithItem:_textField attribute:NSLayoutAttributeTop relatedBy:NSLayoutRelationEqual toItem:self attribute:NSLayoutAttributeTop multiplier:1 constant:SizePref.cellTextFieldVerticalSpace];
        [self addConstraint:_textFieldVerticalSpace];

        
        REGISTER_FOR_SIZE_CHANGE;
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)sizeChanged:(id)sender
{
    [_textField setFont:RetroFont(SizePref.fontSize, NO)];
    _textFieldVerticalSpace.constant = SizePref.cellTextFieldVerticalSpace;
}

- (void)setIsToday:(BOOL)isToday {
    _isToday = isToday;
    [self setNeedsDisplay:YES];
}

- (void)setIsHighlighted:(BOOL)isHighlighted {
    _isHighlighted = isHighlighted;
    [self updateTextColor];
}

- (void)setIsInCurrentMonth:(BOOL)isInCurrentMonth {
    _isInCurrentMonth = isInCurrentMonth;
    [self updateTextColor];
}

- (void)setIsSelected:(BOOL)isSelected
{
    if (isSelected != _isSelected) {
        _isSelected = isSelected;
        [self setNeedsDisplay:YES];
    }
}

- (void)setIsHovered:(BOOL)isHovered
{
    if (isHovered != _isHovered) {
        _isHovered = isHovered;
        [self setNeedsDisplay:YES];
    }
}

- (void)setDotColors:(NSArray<NSColor *> *)dotColors
{
    _dotColors = dotColors;
    [self setNeedsDisplay:YES];
}

- (void)updateTextColor {
    self.textField.textColor = self.isInCurrentMonth ? Theme.currentMonthTextColor : Theme.noncurrentMonthTextColor;
}

- (void)drawRect:(NSRect)dirtyRect
{
    NSRect r = NSIntegralRect(NSInsetRect(self.bounds, 3, 3));
    if (self.isToday) {
        [Theme.todayCellColor set];
        NSFrameRectWithWidth(r, 2);
    }
    else if (self.isSelected) {
        RetroDrawBox(r, nil, self.isFlipped);
    }
    else if (self.isHovered) {
        [Theme.hoveredCellColor set];
        NSFrameRectWithWidth(r, 1);
    }
    if (self.dotColors) {
        NSArray<NSColor *> *colors = self.dotColors.count ? self.dotColors : @[self.textField.textColor];
        CGFloat w = round(SizePref.cellDotWidth);
        CGFloat step = w + 2;
        CGFloat x = round(NSMidX(self.bounds) - (colors.count * step - 2) / 2);
        CGFloat y = NSMinY(self.bounds) + w + 2;
        for (NSColor *c in colors) {
            [c set];
            NSRectFill(NSMakeRect(x, y, w, w));
            x += step;
        }
    }
}

@end
