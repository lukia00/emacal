//
//  AgendaViewController.h
//  Itsycal
//
//  Created by Sanjay Madan on 2/18/15.
//  Copyright (c) 2015 mowglii.com. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import "MoTableView.h"

@protocol AgendaDelegate;

@interface AgendaViewController : NSViewController <NSTableViewDataSource, NSTableViewDelegate, MoTableViewDelegate, NSMenuDelegate>

@property (nonatomic, weak) NSCalendar *nsCal;
@property (nonatomic) MoTableView *tv;
// Rows: NSDate (a day's heading) and EventInfo (an event or an
// empty day).
@property (nonatomic) NSArray *events;
@property (nonatomic, weak) id<AgendaDelegate> delegate;
@property (nonatomic) BOOL showLocation;

// Reload and scroll to the top.
- (void)reloadData;
// Reload without scrolling, for when only the data changed, so the
// user doesn't lose their place.
- (void)reloadDataKeepingScrollPosition;
- (void)scrollToTop;
- (void)dimEventsIfNecessary;
- (BOOL)clickFirstActiveZoomButton;

@end

@class EKEvent;

@protocol AgendaDelegate <NSObject>

@optional
- (void)agendaHoveredOverRow:(NSInteger)row;
- (void)agendaWantsToDeleteEvent:(EKEvent *)event;
- (void)agendaShowCalendarAppAtDate:(NSDate *)date;
- (CGFloat)agendaMaxPossibleHeight;

@end
