//
//  EventCenter.h
//  Itsycal
//
//  Created by Sanjay Madan on 2/12/15.
//  Copyright (c) 2015 mowglii.com. All rights reserved.
//

#import <Foundation/Foundation.h>
#import <EventKit/EventKit.h>
#import "MoDate.h"

// =========================================================================
// EventCenter
// Provide calendar and event data.
// =========================================================================

@protocol EventCenterDelegate;
@class EventInfo;

// The emacs binary emacal runs, or nil if none is found.
NSString *OrgEmacsPath(void);
// The color of Org entries, from Settings.
NSColor *OrgColor(void);

@interface EventCenter : NSObject

// Did the user grant calendar access?
@property (nonatomic, readonly) BOOL calendarAccessGranted;

@property (nonatomic, readonly) NSString *defaultCalendarIdentifier;

// Delegate is responsible for...
@property (nonatomic, weak) id<EventCenterDelegate> delegate;

// Not-done org TODOs with no SCHEDULED or DEADLINE (emacal-export.el's "todos").
@property (nonatomic, readonly) NSArray<NSDictionary *> *orgTodos;

- (instancetype)initWithCalendar:(NSCalendar *)calendar delegate:(id<EventCenterDelegate>)delegate;

- (EKEvent *)newEvent;

// Save a new event and register its undo (remove it) and
// redo (save it again) with undoManager. Undo and redo do
// nothing but beep if the event has changed since, e.g. in
// Calendar or on another device.
- (BOOL)saveNewEvent:(EKEvent *)event undoManager:(NSUndoManager *)undoManager error:(NSError **)error;

- (BOOL)removeEvent:(EKEvent *)event span:(EKSpan)span error:(NSError **)error;

- (void)fetchEvents;

// Sorted array of 2 types: NSStrings and CalendarInfo objects.
// The NSStrings are the names of calendar sources.
// The CalendarInfo objects describe the calendars in those sources.
// Alphabetical by source, then calendar title. Each source is
// followed by its calendars. Datasource for Prefs tableview.
- (NSArray *)sourcesAndCalendars;

// A dict that maps dates to an array of EventInfo objects.
// Only contains events for user's selected (i.e. filtered) calendars.
- (NSDictionary *)filteredEventsForDate;

// When the user selects/unselects calendars in Prefs, we update
// the list of selected calendars.
- (void)updateSelectedCalendarsForIdentifier:(NSString *)identifier selected:(BOOL)selected;

// Clear cached events and refetch.
- (void)refetchAll;

// Refresh event store.
- (void)refresh;

@end

// =========================================================================
// EventCenterDelegate
// =========================================================================

@protocol EventCenterDelegate <NSObject>

- (void)eventCenterEventsChanged;
- (MoDate)fetchStartDate;
- (MoDate)fetchEndDate; // Exclusive
- (MoDate)todayDate;    // Also fetched, for the meeting indicator

@end

// =========================================================================
// CalendarInfo
// =========================================================================

@interface CalendarInfo : NSObject

@property (nonatomic) EKCalendar *calendar;
@property (nonatomic) BOOL selected;

@end

// =========================================================================
// EventInfo
// =========================================================================

// An EventInfo describes an event on a date. If event is nil,
// there are no events on that date (the agenda shows an empty row).
@interface EventInfo : NSObject

@property (nonatomic) EKEvent *event;   // nil if there's no event on this date
// The day this is listed under in the agenda (its key in
// -filteredEventsForDate). An event that spans several days has an
// EventInfo for each, so this can be after the event's start date.
@property (nonatomic) NSDate *date;
// The event, as an EKCalendarItem.
@property (nonatomic, readonly) EKCalendarItem *item;
// item's location without surrounding whitespace, or nil if that
// leaves nothing.
@property (nonatomic, readonly) NSString *location;
// The event's start and end dates.
@property (nonatomic, readonly) NSDate *startDate;
@property (nonatomic, readonly) NSDate *endDate;
// The event is an all-day event. Unlike isAllDay, NO for a timed
// event spanning this date.
@property (nonatomic, readonly) BOOL isRealAllDay;
@property (nonatomic) BOOL isStartDate; // event starts, but doesn't end, on this date
@property (nonatomic) BOOL isEndDate;   // event ends, but doesn't start, on this date
@property (nonatomic) BOOL isAllDay;    // event is all-day, or spans across this date
// Zoom, Google Meet, Microsoft Teams, etc. URL found in the event's
// location, URL or notes, or nil. Set by EventCenter on its background
// queue before the EventInfo is published, and never changed after that.
@property (nonatomic, readonly) NSURL *meetingURL;
// An org agenda entry from emacal-export.el (its JSON object), or nil.
// Its event is an unsaved EKEvent that is never written to the store.
@property (nonatomic) NSDictionary *orgEntry;
@end

// meetingURL converted to an app link (zoommtg://, msteams://, chime://)
// if the meeting's app is installed; otherwise meetingURL unchanged.
NSURL *AppLinkForMeetingURL(NSURL *meetingURL);
