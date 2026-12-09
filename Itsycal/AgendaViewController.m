//
//  AgendaViewController.m
//  Itsycal
//
//  Created by Sanjay Madan on 2/18/15.
//  Copyright (c) 2015 mowglii.com. All rights reserved.
//

#import "Itsycal.h"
#import "AgendaViewController.h"
#import "AgendaPopoverVC.h"
#import "EventCenter.h"
#import "MoButton.h"
#import "MoPopover.h"
#import "MoUtils.h"
#import "MoVFLHelper.h"
#import "Themer.h"
#import "Sizer.h"

static NSString *kColumnIdentifier    = @"Column";
static NSString *kDateCellIdentifier  = @"DateCell";
static NSString *kEventCellIdentifier = @"EventCell";

@interface AgendaRowView : NSTableRowView
@property (nonatomic) BOOL isHovered;
@end

@interface AgendaDateCell : NSView
@property (nonatomic) NSTextField *dayTextField;
@property (nonatomic) NSTextField *DOWTextField;
@property (nonatomic, weak) NSDate *date;
@property (nonatomic) NSLayoutConstraint *dayTrailingConstraint;
- (void)sizeChanged:(id)sender;
@end

@interface AgendaEventCell : NSView
@property (nonatomic) NSGridView *grid;
@property (nonatomic) NSTextField *titleTextField;
@property (nonatomic) NSTextField *locationTextField;
@property (nonatomic) NSTextField *durationTextField;
@property (nonatomic) MoButton *btnVideo;
@property (nonatomic, weak) EventInfo *eventInfo;
@property (nonatomic) BOOL dim;
@end

#pragma mark -
#pragma mark AgendaViewController

// =========================================================================
// AgendaViewController
// =========================================================================

@implementation AgendaViewController
{
    MoPopover *_popover;
    EventInfo *_popoverEventInfo; // event shown in _popover
    BOOL _flashScrollers; // after the next layout, if the agenda scrolls
}

- (void)loadView
{
    // View controller content view
    NSView *v = [NSView new];

    // Calendars table view
    _tv = [MoTableView new];
    _tv.target = self;
    _tv.action = @selector(showPopover:);
    _tv.doubleAction = @selector(showCalendarApp:);
    _tv.menu = [NSMenu new];
    _tv.menu.delegate = self;
    _tv.headerView = nil;
    _tv.allowsColumnResizing = NO;
    _tv.intercellSpacing = NSMakeSize(0, 0);
    _tv.backgroundColor = NSColor.clearColor;
    _tv.floatsGroupRows = YES;
    _tv.refusesFirstResponder = YES;
    _tv.dataSource = self;
    _tv.delegate = self;
    _tv.style = NSTableViewStylePlain;
    [_tv addTableColumn:[[NSTableColumn alloc] initWithIdentifier:kColumnIdentifier]];
    
    // Calendars enclosing scrollview
    NSScrollView *tvContainer = [NSScrollView new];
    tvContainer.translatesAutoresizingMaskIntoConstraints = NO;
    tvContainer.drawsBackground = NO;
    tvContainer.hasVerticalScroller = NO; // see -viewDidLayout
    tvContainer.documentView = _tv;
    
    [v addSubview:tvContainer];
    [v addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|[tv]|" options:0 metrics:nil views:@{@"tv": tvContainer}]];
    [v addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"V:|[tv]|" options:0 metrics:nil views:@{@"tv": tvContainer}]];
    
    self.view = v;
}

- (void)viewWillAppear
{
    [super viewWillAppear];
    [self reloadData];
}

- (void)viewDidLayout
{
    // Calculate height of view based on _tv row heights.
    // We set the view's height using preferredContentSize.
    NSInteger rows = [_tv numberOfRows];
    CGFloat height = 0;
    for (NSInteger row = 0; row < rows; ++row) {
        height += [self tableView:_tv heightOfRow:row];
    }
    if ([self.identifier isEqualToString:@"AgendaVC"]) {
        // Limit height so everything fits on the screen.
        CGFloat maxHeight = [self.delegate agendaMaxPossibleHeight];
        // Show the scroller only when the agenda scrolls, i.e. when it's
        // limited. Not autohiding: the view only gets its new height
        // later (see the hack below), so autohiding would show the
        // scroller for a moment whenever the rows outgrow the old height.
        NSScrollView *scrollView = _tv.enclosingScrollView;
        scrollView.hasVerticalScroller = height > maxHeight;
        if (_flashScrollers && scrollView.hasVerticalScroller) {
            [scrollView flashScrollers];
        }
        height = MIN(height, maxHeight);
    }
    _flashScrollers = NO;
    // If height is 0, we make it 0.001 which is effectively the
    // same dimension. When preferredContentSize is zero, it is
    // ignored, so we use a non-zero value that has the same
    // effect. Without this, the size won't shrink to zero when
    // transitioning from an agenda with events to one without.
    height = MAX(height, 0.001);

    // 😭😭😭 Hack alert!
    // On macOS Sonoma 14.3.1, window drawing (specifically the drawing done
    // by `ItsycalWindow`) is corrupted when:
    //   1. There are many events making the agenda too big to fit on-screen.
    //   2. The user has 2 monitors and switches to the smaller one.
    // I have no idea why setting `preferredContentSize` via a call to
    // `-performSelectorOnMainThread:withObject:waitUntilDone` works while
    // simply setting it here as we used to do no longer does.
    NSSize prefSize = NSMakeSize(NSWidth(_tv.frame), height);
    NSValue *value = [NSValue valueWithSize:prefSize];
    [self performSelectorOnMainThread:@selector(setPreferredContentSizeHack:) 
                           withObject:value waitUntilDone:NO];
}

- (void)setPreferredContentSizeHack:(NSValue *)value
{
    // See -viewDidLayout for why this is done here.
    self.preferredContentSize = value.sizeValue;
}

- (void)updateViewConstraints
{
    // Tell _tv that row heights need to be recalculated.
    NSIndexSet *indexSet = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, [_tv numberOfRows])];
    [NSAnimationContext beginGrouping];
    [[NSAnimationContext currentContext] setDuration:0];
    [_tv noteHeightOfRowsWithIndexesChanged:indexSet];
    [NSAnimationContext endGrouping];
    [super updateViewConstraints];
}

- (void)setShowLocation:(BOOL)showLocation
{
    if (_showLocation != showLocation) {
        _showLocation = showLocation;
        [self reloadData];
    }
}

- (void)reloadData
{
    [_tv reloadData];
    [self scrollToTop];
    _flashScrollers = YES; // in -viewDidLayout
    [self.view setNeedsLayout:YES];
    [_popover close];
}

- (void)reloadDataKeepingScrollPosition
{
    // NSTableView keeps its scroll position when it reloads, and the
    // scroll view clamps it if the rows got shorter.
    [_tv reloadData];
    [self.view setNeedsLayout:YES];
    [_popover close];
}

- (void)scrollToTop
{
    [_tv scrollRowToVisible:0];
}

#pragma mark -
#pragma mark TableView context menu

- (void)menuNeedsUpdate:(NSMenu *)menu
{
    // Invoked just before menu is to be displayed.
    // Show a context menu ONLY for non-group rows.
    [menu removeAllItems];
    NSInteger row = _tv.clickedRow;
    if (row < 0 || [self tableView:_tv isGroupRow:row] ||
        [self tableView:_tv isEmptyEventRow:row]) return;
    // Capture what each item acts on now, in representedObject.
    // self.events can be replaced (e.g. after a calendar change) while
    // the menu is open, so the actions must not look up the row again.
    EventInfo *info = self.events[row];
    NSMenuItem *item;
    item = [menu addItemWithTitle:NSLocalizedString(@"Open Calendar", nil) action:@selector(showCalendarApp:) keyEquivalent:@""];
    item.representedObject = [self dateForEventRow:row];
    item = [menu addItemWithTitle:NSLocalizedString(@"Copy", nil) action:@selector(copyEventToPasteboard:) keyEquivalent:@""];
    item.representedObject = [self pasteboardTextForEventRow:row];
    // Only offer links that can be shared, not app links like zoommtg://.
    NSString *scheme = info.meetingURL.scheme.lowercaseString;
    if ([scheme isEqualToString:@"https"] || [scheme isEqualToString:@"http"]) {
        item = [menu addItemWithTitle:NSLocalizedString(@"Copy Meeting Link", nil) action:@selector(copyMeetingURLToPasteboard:) keyEquivalent:@""];
        item.representedObject = info.meetingURL;
    }
    if (info.event.calendar.allowsContentModifications && !info.orgEntry) {
        item = [menu addItemWithTitle:NSLocalizedString(@"Delete…", nil) action:@selector(deleteEvent:) keyEquivalent:@""];
        item.representedObject = info;
    }
    // Never show menu item images, whatever the system configuration.
    for (NSMenuItem *menuItem in menu.itemArray) {
        menuItem.preferredImageVisibility = NSMenuItemImageVisibilityHidden;
    }
}

#pragma mark -
#pragma mark Copy

- (void)copyEventToPasteboard:(NSMenuItem *)sender
{
    // Text was captured when the menu was built. See -menuNeedsUpdate:.
    NSString *eventText = sender.representedObject;
    if (eventText == nil) return;
    [[NSPasteboard generalPasteboard] clearContents];
    [[NSPasteboard generalPasteboard] writeObjects:@[eventText]];
}

- (NSString *)pasteboardTextForEventRow:(NSInteger)row
{
    AgendaEventCell *cell = [_tv viewAtColumn:0 row:row makeIfNecessary:NO];

    if (cell == nil) return nil; // should not happen

    EventInfo *info = cell.eventInfo;
    NSString *duration = DateRangeString(info.startDate, info.endDate, info.isRealAllDay);
    NSString *eventText = [NSString stringWithFormat:@"%@\n%@\n%@%@",
                           cell.titleTextField.stringValue,
                           duration,
                           cell.locationTextField.stringValue,
                           cell.locationTextField.stringValue.length > 0 ? @"\n" : @""];
    return eventText;
}

- (void)copyMeetingURLToPasteboard:(NSMenuItem *)sender
{
    // URL was captured when the menu was built. See -menuNeedsUpdate:.
    NSURL *url = sender.representedObject;
    if (url == nil) return;
    // Provide both URL and plain-text types. Writing the NSURL alone
    // omits plain text, so it won't paste into plain-text fields.
    NSPasteboardItem *item = [NSPasteboardItem new];
    [item setString:url.absoluteString forType:NSPasteboardTypeURL];
    [item setString:url.absoluteString forType:NSPasteboardTypeString];
    [[NSPasteboard generalPasteboard] clearContents];
    [[NSPasteboard generalPasteboard] writeObjects:@[item]];
}

#pragma mark -
#pragma mark TableView click actions

- (void)showPopoverForRow:(NSInteger)row
{
    if (row == -1 || [self tableView:_tv isGroupRow:row] ||
        [self tableView:_tv isEmptyEventRow:row]) return;

    if (!_popover) {
        AgendaPopoverVC *popoverVC = [AgendaPopoverVC new];
        __weak AgendaViewController *weakSelf = self;
        popoverVC.deleteHandler = ^{
            AgendaViewController *strongSelf = weakSelf;
            if (strongSelf == nil) return;
            [strongSelf deleteEventInfo:strongSelf->_popoverEventInfo];
        };
        _popover = [MoPopover new];
        _popover.contentViewController = popoverVC;
        _popover.behavior = NSPopoverBehaviorTransient;
        _popover.animates = NO;
        // Enable coloring the full background including the arrow.
        // See AgendaPopoverVC -loadView.
        _popover.hasFullSizeContent = YES;
    }
    
    AgendaEventCell *cell = [_tv viewAtColumn:0 row:row makeIfNecessary:NO];
    
    if (!cell) return; // should never happen
    
    AgendaPopoverVC *popoverVC = (AgendaPopoverVC *)_popover.contentViewController;
    [popoverVC populateWithEventInfo:cell.eventInfo];
    // Keep the event itself, not its row. self.events can be replaced
    // while the popover is open. See -deleteEventInfo:.
    _popoverEventInfo = cell.eventInfo;
    
    NSRect positionRect = NSInsetRect([_tv rectOfRow:row], 8, 0);
    [_popover showRelativeToRect:positionRect ofView:_tv preferredEdge:NSRectEdgeMinX];
    // Force a layout pass now that the view is in a window. This ensures
    // preferredMaxLayoutWidth is set on wrapping NSTextField labels before
    // fittingSize is queried, preventing an incorrectly short popover on
    // first display (second display would have been correct without this).
    [popoverVC.view layoutSubtreeIfNeeded];
    [_popover setContentSize:popoverVC.size];
    [popoverVC popoverDidShow];
}

- (void)showPopover:(id)sender
{
    if (_tv.clickedRow == -1 || [self tableView:_tv isGroupRow:_tv.clickedRow] ||
        [self tableView:_tv isEmptyEventRow:_tv.clickedRow]) return;

    [self showPopoverForRow:_tv.clickedRow];
}

- (void)showCalendarApp:(id)sender
{
    NSDate *clickedDate = nil;
    if ([sender isKindOfClass:[NSMenuItem class]]) {
        // Date was captured when the menu was built. See -menuNeedsUpdate:.
        clickedDate = [(NSMenuItem *)sender representedObject];
    } else {
        // Double click; clickedRow is current.
        if (_tv.clickedRow == -1 || [self tableView:_tv isGroupRow:_tv.clickedRow]) return;
        clickedDate = [self dateForEventRow:_tv.clickedRow];
    }
    if (!clickedDate) return; // should never happen
    if (self.delegate && [self.delegate respondsToSelector:@selector(agendaShowCalendarAppAtDate:)]) {
        [self.delegate agendaShowCalendarAppAtDate:clickedDate];
    }
}

- (NSDate *)dateForEventRow:(NSInteger)row
{
    // The day the event row (an EventInfo row) is listed under. We use
    // this instead of the event's startDate because spanning events
    // might start on a different date from the one that was clicked.
    id obj = self.events[row];
    return [obj isKindOfClass:[EventInfo class]] ? ((EventInfo *)obj).date : nil;
}

#pragma mark -
#pragma mark TableView delegate/datasource

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
    return self.events == nil ? 0 : self.events.count;
}

- (NSTableRowView *)tableView:(MoTableView *)tableView rowViewForRow:(NSInteger)row
{
    AgendaRowView *rowView = [_tv makeViewWithIdentifier:@"RowView" owner:self];
    if (rowView == nil) {
        rowView = [AgendaRowView new];
        rowView.identifier = @"RowView";
    }
    rowView.isHovered = tableView.hoverRow == row;
    return rowView;
}

- (NSView *)tableView:(MoTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    NSView *v = nil;
    id obj = self.events[row];
    
    if ([obj isKindOfClass:[NSDate class]]) {
        AgendaDateCell *cell = [_tv makeViewWithIdentifier:kDateCellIdentifier owner:self];
        if (cell == nil) cell = [AgendaDateCell new];
        cell.date = obj;
        cell.dayTextField.stringValue = [self dayStringForDate:obj];
        cell.DOWTextField.stringValue = [self DOWStringForDate:obj];
        cell.dayTextField.textColor = Theme.agendaDayTextColor;
        cell.DOWTextField.textColor = Theme.agendaDOWTextColor;
        if ([(NSDate*)obj hasNoEvents]) {
            cell.dayTextField.textColor = NSColor.tertiaryLabelColor;
            cell.DOWTextField.textColor = NSColor.tertiaryLabelColor;
        }
        v = cell;
    }
    else {
        EventInfo *info = obj;
        AgendaEventCell *cell = [_tv makeViewWithIdentifier:kEventCellIdentifier owner:self];
        if (!cell) cell = [AgendaEventCell new];
        [self populateEventCell:cell withInfo:info];
        v = cell;
    }
    return v;
}

- (CGFloat)tableView:(NSTableView *)tableView heightOfRow:(NSInteger)row
{
    // Keep a cell around for measuring event cell height.
    static AgendaDateCell *dateCell = nil;
    static AgendaEventCell *eventCell = nil;
    
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        eventCell = [AgendaEventCell new];
        dateCell = [AgendaDateCell new];
        dateCell.frame = NSMakeRect(0, 0, NSWidth(self->_tv.frame), 999); // only width is important here
        dateCell.dayTextField.integerValue = 21;
    });
    
    CGFloat height = dateCell.fittingSize.height;
    id obj = self.events[row];
    if ([obj isKindOfClass:[EventInfo class]]) {
        eventCell.frame = NSMakeRect(0, 0, NSWidth(_tv.frame), 999); // only width is important here
        [self populateEventCell:eventCell withInfo:obj];
        height = eventCell.fittingSize.height;
    }
    return height;
}

- (BOOL)tableView:(NSTableView *)tableView isGroupRow:(NSInteger)row
{
    // Date headings, which float.
    return [self.events[row] isKindOfClass:[NSDate class]];
}

- (BOOL)tableView:(NSTableView *)tableView isEmptyEventRow:(NSInteger)row
{
    id obj = self.events[row];
    return ([obj isKindOfClass:[EventInfo class]] &&
            ((EventInfo *)obj).item == nil);
}

- (BOOL)tableView:(NSTableView *)tableView shouldSelectRow:(NSInteger)row
{
    return NO; // disable selection
}

- (void)tableView:(MoTableView *)tableView didHoverOverRow:(NSInteger)hoveredRow
{
    BOOL showPopoverOnHover = [[NSUserDefaults standardUserDefaults] boolForKey:kShowEventPopoverOnHover];
    if (hoveredRow == -1 || [self tableView:_tv isGroupRow:hoveredRow] ||
        [self tableView:_tv isEmptyEventRow:hoveredRow]) {
        if (showPopoverOnHover && hoveredRow != -1) {
            [_popover close];
        }
        hoveredRow = -1;
    }
    for (NSInteger row = 0; row < [_tv numberOfRows]; row++) {
        if (![self tableView:_tv isGroupRow:row]) {
            BOOL isEmptyEventRow = [self tableView:_tv isEmptyEventRow:row];
            BOOL isHovered = (row == hoveredRow && !isEmptyEventRow);
            AgendaRowView *rowView = [_tv rowViewAtRow:row makeIfNecessary:NO];
            rowView.isHovered = isHovered;
            if (showPopoverOnHover && isHovered) {
                [self showPopoverForRow:hoveredRow];
            }
        }
    }
    if (self.delegate && [self.delegate respondsToSelector:@selector(agendaHoveredOverRow:)]) {
        [self.delegate agendaHoveredOverRow:hoveredRow];
    }
}

#pragma mark -
#pragma mark Delete event

- (void)deleteEvent:(NSMenuItem *)sender
{
    [self deleteEventInfo:sender.representedObject];
}

- (void)deleteEventInfo:(EventInfo *)info
{
    // Act on a captured EventInfo, not a row index. self.events can be
    // replaced while the menu or popover is open.
    if (info.event == nil || info.orgEntry || !info.event.calendar.allowsContentModifications) return;
    // The event may have changed or been deleted elsewhere since the menu
    // or popover opened. Refresh it; NO means it no longer exists.
    if (![info.event refresh]) return;
    if (self.delegate && [self.delegate respondsToSelector:@selector(agendaWantsToDeleteEvent:)]) {
        [self.delegate agendaWantsToDeleteEvent:info.event];
    }
}

#pragma mark -
#pragma mark Format Agenda Strings

- (NSString *)dayStringForDate:(NSDate *)date
{
    static NSDateFormatter *dateFormatter = nil;
    if (dateFormatter == nil) {
        dateFormatter = [NSDateFormatter new];
        dateFormatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        dateFormatter.calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        dateFormatter.dateFormat = @"MM-dd";
    }
    dateFormatter.timeZone = [NSTimeZone localTimeZone];
    return [dateFormatter stringFromDate:date];
}

- (NSString *)DOWStringForDate:(NSDate *)date
{
    static NSDateFormatter *dateFormatter = nil;
    if (dateFormatter == nil) {
        dateFormatter = [NSDateFormatter new];
    }
    dateFormatter.timeZone = [NSTimeZone localTimeZone];
    if ([self.nsCal isDateInToday:date] || [self.nsCal isDateInTomorrow:date]) {
        dateFormatter.doesRelativeDateFormatting = YES;
        dateFormatter.dateStyle = NSDateFormatterMediumStyle;
        dateFormatter.timeStyle = NSDateFormatterNoStyle;
    }
    else {
        dateFormatter.doesRelativeDateFormatting = NO;
        [dateFormatter setLocalizedDateFormatFromTemplate:@"EEEE"];
    }
    return [dateFormatter stringFromDate:date];
}

- (void)populateEventCell:(AgendaEventCell *)cell withInfo:(EventInfo *)info
{
    static NSDateFormatter *timeFormatter = nil;
    static NSDateIntervalFormatter *intervalFormatter = nil;
    if (timeFormatter == nil) {
        timeFormatter = [NSDateFormatter new];
        timeFormatter.dateStyle = NSDateFormatterNoStyle;
        timeFormatter.timeStyle = NSDateFormatterShortStyle;
    }
    if (intervalFormatter == nil) {
        intervalFormatter = [NSDateIntervalFormatter new];
        intervalFormatter.dateStyle = NSDateIntervalFormatterNoStyle;
        intervalFormatter.timeStyle = NSDateIntervalFormatterShortStyle;
    }

    // There are no events on this date.
    if (!info.item) {
        cell.eventInfo = nil;
        cell.dim = YES;
        cell.titleTextField.stringValue = @"";
        cell.titleTextField.textColor = NSColor.tertiaryLabelColor;
        [cell.grid rowAtIndex:1].hidden = YES; // hide location row
        [cell.grid rowAtIndex:2].hidden = YES; // hide duration row
        cell.btnVideo.enabled = NO;
        cell.btnVideo.hidden = YES;
        return;
    }

    NSString *title = @"";
    NSString *location = @"";
    NSString *duration = @"";
    timeFormatter.timeZone  = [NSTimeZone localTimeZone];
    intervalFormatter.timeZone = nil; // Force tz update on macOS 10.13
    intervalFormatter.timeZone  = [NSTimeZone localTimeZone];
    // Needed to pick up 12/24 hr time system preference change:
    intervalFormatter.locale = DateIntervalFormatterLocale();
    
    cell.eventInfo = info;

    if (info && info.item) {
        if (info.item.title) {
            // If title has newlines or stretches of whitespace, compress
            // them into a single space.
            title = [[info.item.title componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] componentsJoinedByString:@" "];
        }
        if (info.location) location = info.location;
    }
    
    // Hide location row IF !self.showLocation OR there's no location string.
    [cell.grid rowAtIndex:1].hidden = (!self.showLocation || location.length == 0);
    
    // Hide duration row for all day events.
    [cell.grid rowAtIndex:2].hidden = info.isAllDay;
    
    if (info.isAllDay == NO) {
        if (info.isStartDate == YES) {
            if (info.event.startDate != nil) {
                duration = [timeFormatter stringFromDate:info.event.startDate];
            }
        }
        else if (info.isEndDate == YES) {
            if (info.event.endDate != nil) {
                NSString *ends = NSLocalizedString(@"ends", @"Spanning event ends");
                duration = [NSString stringWithFormat:@"%@ %@", ends, [timeFormatter stringFromDate:info.event.endDate]];
            }
        }
        else {
            if (info.event.startDate != nil && info.event.endDate != nil) {
                duration = [intervalFormatter stringFromDate:info.event.startDate toDate:info.event.endDate];
            }
        }
        duration = StringByStrippingZeroMinutes(duration);
    }

    // Virtual meeting button.
    cell.btnVideo.enabled = NO;
    cell.btnVideo.hidden = info.meetingURL ? NO : YES;
    cell.btnVideo.actionBlock = nil;
    cell.btnVideo.contentTintColor = nil;

    cell.titleTextField.stringValue = title;
    cell.titleTextField.textColor = Theme.agendaEventTextColor;
    cell.locationTextField.stringValue = location;
    cell.locationTextField.textColor = Theme.agendaEventDateTextColor;
    cell.durationTextField.stringValue = duration;
    cell.durationTextField.textColor = Theme.agendaEventDateTextColor;

    // If event's endDate is today and is past, dim event.
    cell.dim = NO;
    if ([info.orgEntry[@"done"] isEqual:@YES]
        || (info.event && !info.isStartDate && !info.isAllDay
            && [self.nsCal isDateInToday:info.event.endDate]
            && [NSDate.date compare:info.event.endDate] == NSOrderedDescending)) {
        cell.titleTextField.textColor = Theme.agendaEventDateTextColor;
        cell.dim = YES;
    }
    
    // Enable the zoom button 15 minutes prior to event start until end.
    // If the user prefers, button can remain enabled indefinitely.
    NSDate *fifteenMinutesPrior = info.event ? MeetingJoinableThreshold(info.event, self.nsCal) : nil;
    if (info.meetingURL && !info.event.isAllDay
        && [fifteenMinutesPrior compare:NSDate.date] == NSOrderedAscending
        && ([NSDate.date compare:info.event.endDate] == NSOrderedAscending
            || [NSUserDefaults.standardUserDefaults boolForKey:kEnableMeetingButtonIndefinitely])) {
        cell.btnVideo.enabled = YES;
        cell.btnVideo.contentTintColor = Theme.todayCellColor;
        cell.btnVideo.actionBlock = ^{
            [NSWorkspace.sharedWorkspace openURL:AppLinkForMeetingURL(info.meetingURL)];
        };
    }
}

#pragma mark -
#pragma mark Dim past events

- (void)dimEventsIfNecessary
{
    // If the user has the window showing, reload the agenda cells.
    // This will redraw the events, dimming if necessary.
    // This also enables/disables zoom buttons if necessary
    // depending on whether a virtual meeting is in progress.
    if (self.view.window.isVisible) {
        [_tv reloadData];
    }
}

#pragma mark -
#pragma mark Click first active Zoom button

- (BOOL)clickFirstActiveZoomButton
{
    for (NSInteger row = 0; row < _tv.numberOfRows; row++) {
        NSView *view = [_tv viewAtColumn:0 row:row makeIfNecessary:NO];
        if ([view isKindOfClass:[AgendaEventCell class]]) {
            AgendaEventCell *cell = (AgendaEventCell *)view;
            if (cell.btnVideo.enabled) {
                [cell.btnVideo performClick:self];
                return YES;
            }
        }
    }
    return NO;
}

@end

#pragma mark -
#pragma mark Agenda Row View

// =========================================================================
// AgendaRowView
// =========================================================================

@implementation AgendaRowView

- (void)drawBackgroundInRect:(NSRect)dirtyRect {
    if (self.isHovered) {
        [Theme.agendaHoverColor set];
        NSRect rect = NSInsetRect(self.bounds, 8, 1);
        NSRectFill(NSIntegralRect(rect));
    }
}

- (void)setIsHovered:(BOOL)isHovered {
    if (_isHovered != isHovered) {
        _isHovered = isHovered;
        [self setNeedsDisplay:YES];
    }
}

@end

#pragma mark -
#pragma mark Agenda Date and Event cells

// =========================================================================
// AgendaDateCell
// =========================================================================

@implementation AgendaDateCell

- (instancetype)init
{
    self = [super init];
    if (self) {
        self.identifier = kDateCellIdentifier;
        _dayTextField = [NSTextField labelWithString:@""];
        _dayTextField.translatesAutoresizingMaskIntoConstraints = NO;
        _dayTextField.font = RetroFont(SizePref.fontSize, YES);
        _dayTextField.textColor = Theme.agendaDayTextColor;
        [_dayTextField setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];
        
        _DOWTextField = [NSTextField labelWithString:@""];
        _DOWTextField.translatesAutoresizingMaskIntoConstraints = NO;
        _DOWTextField.font = RetroFont(SizePref.fontSize, YES);
        _DOWTextField.textColor = Theme.agendaDOWTextColor;

        [self addSubview:_dayTextField];
        [self addSubview:_DOWTextField];
        MoVFLHelper *vfl = [[MoVFLHelper alloc] initWithSuperview:self metrics:nil views:NSDictionaryOfVariableBindings(_dayTextField, _DOWTextField)];
        [vfl :@"H:|-10-[_DOWTextField]-(>=4)-[_dayTextField]" :NSLayoutFormatAlignAllLastBaseline];
        [vfl :@"V:|-6-[_dayTextField]-1-|"];
        _dayTrailingConstraint = [self.trailingAnchor constraintEqualToAnchor:_dayTextField.trailingAnchor constant:10];
        _dayTrailingConstraint.active = YES;
        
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
    _dayTextField.font = RetroFont(SizePref.fontSize, YES);
    _DOWTextField.font = RetroFont(SizePref.fontSize, YES);
}

- (void)drawRect:(NSRect)dirtyRect
{
    // Must be opaque so rows can scroll under it.
    [Theme.mainBackgroundColor set];
    NSRectFillUsingOperation(self.bounds, NSCompositingOperationSourceOver);
    [NSColor.tertiaryLabelColor set];
    for (CGFloat x = 10; x < NSWidth(self.bounds) - 10; x += 3) {
        NSRectFillUsingOperation(NSMakeRect(x, NSHeight(self.bounds) - 4, 1, 1), NSCompositingOperationSourceOver);
    }
}

@end

// =========================================================================
// AgendaEventCell
// =========================================================================

@implementation AgendaEventCell {
    NSLayoutConstraint *_gridLeadingConstraint;
}

- (instancetype)init
{
    // Convenience function for making labels.
    NSTextField* (^label)(void) = ^NSTextField* () {
        NSTextField *lbl = [NSTextField labelWithString:@""];
        lbl.font = RetroFont(SizePref.fontSize, NO);
        lbl.lineBreakMode = NSLineBreakByTruncatingTail;
        lbl.allowsExpansionToolTips = YES;
        return lbl;
    };
    self = [super init];
    if (self) {
        self.identifier = kEventCellIdentifier;
        _titleTextField = label();
        _titleTextField.maximumNumberOfLines = 1;
        _locationTextField = label();
        _locationTextField.maximumNumberOfLines = 2;
        _durationTextField = label();
        
        _btnVideo = [MoButton new];
        _btnVideo.bordered = 0;
        [self updateVideoImage];
        
        /*
         Outer box = self
         Middle box = grid
         Innermost box = durationGrid
         a = _gridLeadingConstraint
         +------------------------------------------+
         |     |                                    |
         |     3                                    |
         |     |                                    |
         |   +---------------------------------+    |
         |-a-|[titleTextField]                 |-11-|
         |   |[locationTextField]              |    |
         |   |+-------------------------------+|    |
         |   ||[durationTextField], [btnVideo]||    |
         |   |+-------------------------------+|    |
         |   +---------------------------------+    |
         |     |                                    |
         |     3                                    |
         |     |                                    |
         +------------------------------------------+
         */
        
        NSGridView *durationGrid = [NSGridView gridViewWithViews:@[@[_durationTextField, _btnVideo]]];
        durationGrid.rowSpacing = 0;
        [durationGrid setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
        
        _grid = [NSGridView gridViewWithViews:@[@[_titleTextField],
                                                @[_locationTextField],
                                                @[durationGrid]]];
        _grid.translatesAutoresizingMaskIntoConstraints = NO;
        _grid.rowSpacing = 0;
        [self addSubview:_grid];
        
        MoVFLHelper *vfl = [[MoVFLHelper alloc] initWithSuperview:self metrics:nil views:NSDictionaryOfVariableBindings(_grid)];
        [vfl :@"H:[_grid]-11-|"];
        [vfl :@"V:|-3-[_grid]-3-|"];
        
        CGFloat leadingConstant = SizePref.agendaEventLeadingMargin;
        _gridLeadingConstraint = [_grid.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:leadingConstant];
        _gridLeadingConstraint.active = YES;
        
        [_btnVideo.centerYAnchor constraintEqualToAnchor:_durationTextField.centerYAnchor].active = YES;
        
        REGISTER_FOR_SIZE_CHANGE;
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)updateVideoImage
{
    // Size the symbol to the text. MoButton sizes itself to its image,
    // so the size goes in the image, not in the button's symbolConfiguration.
    NSImageSymbolConfiguration *config = [NSImageSymbolConfiguration configurationWithPointSize:SizePref.fontSize weight:NSFontWeightBold];
    NSImage *symbol = [[NSImage imageWithSystemSymbolName:@"video" accessibilityDescription:nil] imageWithSymbolConfiguration:config];
    // Draw the symbol into a plain image. A button lays out a symbol
    // by its baseline, which puts it over half a point above the time at
    // the medium size. A plain image is centered on the time.
    NSImage *image = [NSImage imageWithSize:symbol.size flipped:NO drawingHandler:^BOOL(NSRect dstRect) {
        [symbol drawInRect:dstRect];
        return YES;
    }];
    image.template = YES;
    _btnVideo.image = image;
}

- (void)sizeChanged:(id)sender
{
    _gridLeadingConstraint.constant = SizePref.agendaEventLeadingMargin;
    [self updateVideoImage];
    _titleTextField.font = RetroFont(SizePref.fontSize, NO);
    _locationTextField.font = RetroFont(SizePref.fontSize, NO);
    _durationTextField.font = RetroFont(SizePref.fontSize, NO);
}

- (void)setFrame:(NSRect)frame
{
    [super setFrame:frame];
    // Setting preferredMaxLayoutWidth allows us to calculate height
    // after word-wrapping.
    // margins = leading + trailing margins
    CGFloat margins = _gridLeadingConstraint.constant + 5;
    _titleTextField.preferredMaxLayoutWidth = NSWidth(frame) - margins;
    _locationTextField.preferredMaxLayoutWidth = NSWidth(frame) - margins;
    _durationTextField.preferredMaxLayoutWidth = NSWidth(frame) - margins;
}

- (void)setDim:(BOOL)dim {
    if (_dim != dim) {
        _dim = dim;
        [self setNeedsDisplay:YES];
    }
}

- (NSImage *)pendingPatternImage
{
    static NSImage *patternImage = nil;
    if (!patternImage) {
        patternImage = [NSImage imageWithSize:NSMakeSize(8, 8) flipped:NO drawingHandler:^BOOL(NSRect dstRect) {
            [Theme.pendingBackgroundColor set];
            NSBezierPath *p = [NSBezierPath new];
            [p moveToPoint:NSMakePoint(-2, 2)];
            [p lineToPoint:NSMakePoint(6, 10)];
            [p moveToPoint:NSMakePoint(10, 6)];
            [p lineToPoint:NSMakePoint(2, -2)];
            [p setLineWidth:3];
            [p stroke];
            return YES;
        }];
    }
    return patternImage;
}

- (void)drawRect:(NSRect)dirtyRect
{
    // There are no events on this date. Draw a dash.
    if (!self.eventInfo) {
        [NSColor.tertiaryLabelColor set];
        CGFloat diameter = SizePref.agendaDotWidth/3.0;
        CGFloat y = (NSHeight(self.bounds) - diameter)/2.0;
        NSRect rect = NSMakeRect(11, y, diameter * 3.0, diameter);
        NSRectFill(NSIntegralRect(rect));
        return;
    }

    // Draw a pattern background for events that are pending
    // participation acceptance. Inset and radius match the
    // hover values in AgendaRowView -drawBackgroundInRect:.
    BOOL isTentative = [[self.eventInfo.event valueForKey:@"participationStatus"] integerValue] == EKParticipantStatusTentative;
    BOOL isPending = [[self.eventInfo.event valueForKey:@"participationStatus"] integerValue] == EKParticipantStatusPending;
    if (self.eventInfo.event.hasAttendees && isPending) {
        [[NSColor colorWithPatternImage:[self pendingPatternImage]] set];
        NSRectFill(NSInsetRect(self.bounds, 8, 1));
    }
    // Draw colored dot. Dot is elongated for all-day events.
    // Stroke for tentative and pending events, otherwise fill.
    CGFloat alpha = self.dim ? 0.5 : 1;
    CGFloat x = 11;
    CGFloat yOffset = SizePref.fontSize + 2;
    CGFloat dotWidthX = SizePref.agendaDotWidth;
    CGFloat dotWidthY = dotWidthX;
    NSColor *dotColor = self.eventInfo.event.calendar.color;
    if (self.eventInfo.isAllDay) {
        x += 1;
        yOffset += 2;
        dotWidthX -= 2;
        dotWidthY += 4;
    }
    [[dotColor colorWithAlphaComponent:alpha] set];
    NSBezierPath *p = [NSBezierPath bezierPathWithRect:NSIntegralRect(NSMakeRect(x, NSHeight(self.bounds) - yOffset, dotWidthX, dotWidthY))];
    if (self.eventInfo.event.hasAttendees && (isTentative || isPending)) {
        p.lineWidth = 1.5;
        [p stroke];
    } else {
        [p fill];
    }
}

@end
