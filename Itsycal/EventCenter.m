//
//  EventCenter.m
//  Itsycal
//
//  Created by Sanjay Madan on 2/12/15.
//  Copyright (c) 2015 mowglii.com. All rights reserved.
//

#import <os/log.h>
#import <CoreServices/CoreServices.h>
#import <AppKit/NSWorkspace.h>
#import <AppKit/NSAlert.h>
#import <AppKit/NSGraphics.h>
#import "EventCenter.h"
#import "Itsycal.h"
#import "Themer.h"

// NSUserDefaults key for array of selected calendar IDs.
static NSString *kSelectedCalendars = @"SelectedCalendars";

// meetingURL is readonly in the header; only EventCenter sets it.
@interface EventInfo ()
@property (nonatomic, readwrite) NSURL *meetingURL;
@property (nonatomic) BOOL didCheckMeetingURL; // _queueWork only
@end

// Properties auto-synthesized.
@implementation CalendarInfo @end
@implementation EventInfo
- (EKCalendarItem *)item { return _event; }
- (NSString *)location
{
    NSString *location = [self.item.location stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return location.length > 0 ? location : nil;
}
- (NSDate *)startDate { return _event.startDate; }
- (NSDate *)endDate { return _event.endDate; }
- (BOOL)isRealAllDay { return _event.isAllDay; }
@end

static NSURL *MeetingURLForEvent(EKEvent *event); // see below
static NSComparisonResult CompareItemsOnDay(EventInfo *e1, EventInfo *e2); // see below

typedef EKEvent *(^EventMaker)(EKEventStore *store);
static EventMaker EventMakerForEvent(EKEvent *event); // see below

@implementation EventCenter {                      // Accessed on:
    EKEventStore         *_store;
    NSCalendar           *_cal; // user's calendar; see _nsCal in ViewController.m
    NSMutableDictionary  *_eventsForDate;          // _queueWork
    NSDictionary         *_filteredEventsForDate;  // _queueIsol
    NSMutableIndexSet    *_previouslyFetchedDates; // _queueWork
    NSSet<NSString *>     *_previousIncompleteIDs; // _queueWork
    NSArray              *_sourcesAndCalendars;    // _queueIsol2
    dispatch_queue_t      _queueWork;
    dispatch_queue_t      _queueIsol;
    dispatch_queue_t      _queueIsol2;
    NSDictionary<NSNumber *, NSArray<NSDictionary *> *> *_orgEntriesByJulian; // _queueWork
    EKCalendar           *_orgCalendar;
    dispatch_queue_t      _orgQueue;
    BOOL                  _orgExportRunning;  // _orgQueue
    BOOL                  _orgExportPending;  // _orgQueue
    FSEventStreamRef      _orgStream;
    NSTimer              *_orgTimer;
}

- (instancetype)initWithCalendar:(NSCalendar *)calendar delegate:(id<EventCenterDelegate>)delegate {
    
    EKEventStoreRequestAccessCompletionHandler requestCompletionHandler = ^(BOOL granted, NSError *error) {
        if (granted) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self->_store reset];
                [self refetchAll];
            });
        }
        else {
            // Fail silently. The alternative is to kick out to the
            // delegate so it can display an informative alert. But
            // that would happen every time the user launches Itsycal
            // (including when the system launches it at startup) and
            // seeing the same modal alert would get old fast.
        }
    };
    
    self = [super init];
    if (self) {
        _cal = calendar;
        _delegate = delegate;
        _sourcesAndCalendars = [NSArray new];
        _eventsForDate  = [NSMutableDictionary new];
        _filteredEventsForDate = [NSDictionary new];
        _previouslyFetchedDates = [NSMutableIndexSet new];
        _queueWork = dispatch_queue_create("com.mowglii.Itsycal.queueWork", DISPATCH_QUEUE_SERIAL);
        _queueIsol = dispatch_queue_create("com.mowglii.Itsycal.queueIsol", DISPATCH_QUEUE_SERIAL);
        _queueIsol2 = dispatch_queue_create("com.mowglii.Itsycal.queueIsol2", DISPATCH_QUEUE_SERIAL);
        _store = [EKEventStore new];
        [_store requestFullAccessToEventsWithCompletion:requestCompletionHandler];

        // Refetch everything when the event store has changed.
        __weak __typeof(self) weakSelf = self;
        [[NSNotificationCenter defaultCenter] addObserverForName:EKEventStoreChangedNotification object:_store queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
            [weakSelf refetchAll];
        }];
        [self _startOrgSource];
    }
    return self;
}

- (void)dealloc {
    [self _stopOrgStream];
    if (_orgTimer) {
        [NSUserDefaults.standardUserDefaults removeObserver:self forKeyPath:kOrgDirectory];
        [NSUserDefaults.standardUserDefaults removeObserver:self forKeyPath:kOrgColor];
    }
    [_orgTimer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Public (main thread)

- (BOOL)calendarAccessGranted {
    return [EKEventStore authorizationStatusForEntityType:EKEntityTypeEvent] == EKAuthorizationStatusFullAccess;
}

- (NSString *)defaultCalendarIdentifier {
    EKCalendar *cal = [_store defaultCalendarForNewEvents];
    return cal.calendarIdentifier;
}

- (EKEvent *)newEvent {
    return [EKEvent eventWithEventStore:_store];
}

- (BOOL)saveNewEvent:(EKEvent *)event undoManager:(NSUndoManager *)undoManager error:(NSError **)error {
    if (![_store saveEvent:event span:EKSpanThisEvent commit:YES error:error]) {
        return NO;
    }
    // Redo saves a fresh copy, since an event that has been
    // removed can't be saved again.
    [self _registerUndoForNewEvent:event maker:EventMakerForEvent(event) undoManager:undoManager];
    return YES;
}

- (BOOL)removeEvent:(EKEvent *)event span:(EKSpan)span error:(NSError **)error {
    return [_store removeEvent:event span:span commit:YES error:error];
}

- (void)updateSelectedCalendarsForIdentifier:(NSString *)identifier selected:(BOOL)selected {
    //os_log(OS_LOG_DEFAULT, "%s", __FUNCTION__);
    // The user has selected/unselected a calendar in Prefs.
    // Update the kSelectedCalendars array in NSUserDefaults.
    __block NSMutableArray *selectedCalendars = [NSMutableArray new];
    dispatch_sync(_queueIsol2, ^{
        for (id obj in self->_sourcesAndCalendars) {
            if ([obj isKindOfClass:[CalendarInfo class]]) {
                CalendarInfo *info = obj;
                if ([info.calendar.calendarIdentifier isEqualToString:identifier]) {
                    info.selected = selected;
                }
                if (info.selected) {
                    [selectedCalendars addObject:info.calendar.calendarIdentifier];
                }
            }
        }
    });
    [[NSUserDefaults standardUserDefaults] setObject:selectedCalendars forKey:kSelectedCalendars];
    
    // Filter events based on new calendar selection.
    dispatch_async(_queueWork, ^{
        [self _filterEvents];
    });
}

- (NSArray *)sourcesAndCalendars {
    //os_log(OS_LOG_DEFAULT, "%s", __FUNCTION__);
    __block NSArray *sourcesAndCalendars;
    dispatch_sync(_queueIsol2, ^{
        sourcesAndCalendars = [self->_sourcesAndCalendars copy];
    });
    return sourcesAndCalendars;
}

- (NSDictionary *)filteredEventsForDate {
    //os_log(OS_LOG_DEFAULT, "%s", __FUNCTION__);
    __block NSDictionary *filteredEventsForDate;
    dispatch_sync(_queueIsol, ^{
        filteredEventsForDate = [self->_filteredEventsForDate copy];
    });
    return filteredEventsForDate;
}

- (void)fetchEvents {
    //os_log(OS_LOG_DEFAULT, "%s", __FUNCTION__);
    [self _fetchClearingCache:NO];
}

- (void)refetchAll {
    //os_log(OS_LOG_DEFAULT, "%s", __FUNCTION__);
    // Either the system told us the event store has changed or
    // we were called by the main controller. Clear the cache
    // and refetch the calendar's dates and today.
    [self _fetchClearingCache:YES];
}

// Read the dates to fetch from the delegate, here on the main thread,
// then fetch on _queueWork. If clearCache, refetch the calendars and
// clear the cache first.
- (void)_fetchClearingCache:(BOOL)clearCache {
    MoDate startMoDate = [self.delegate fetchStartDate];
    MoDate endMoDate   = [self.delegate fetchEndDate];
    MoDate today       = [self.delegate todayDate];
    dispatch_async(_queueWork, ^{
        @autoreleasepool {
            if (clearCache) {
                [self _fetchSourcesAndCalendars];
            }
            [self _fetchEventsWithStartDate:startMoDate endDate:endMoDate today:today clearCache:clearCache];
        }
    });
}

- (void)refresh {
    dispatch_async(_queueWork, ^{
        [self->_store reset];
        [self->_store refreshSourcesIfNecessary];
    });
}

#pragma mark - Undo (main thread)

- (void)_registerUndoForNewEvent:(EKEvent *)event maker:(EventMaker)maker undoManager:(NSUndoManager *)undoManager {
    NSString *identifier = event.eventIdentifier;
    NSArray *fingerprint = [self _undoFingerprintForEvent:event];
    __weak NSUndoManager *weakUndoManager = undoManager;
    [undoManager registerUndoWithTarget:self handler:^(EventCenter *ec) {
        // Undo: remove the event, unless it is gone or has
        // changed since we saved it.
        EKEvent *saved = [ec->_store eventWithIdentifier:identifier];
        if (saved == nil || ![[ec _undoFingerprintForEvent:saved] isEqual:fingerprint]) {
            NSBeep();
            return;
        }
        // For a repeating event, saved is the first occurrence,
        // so EKSpanFutureEvents removes the whole series.
        NSError *error = nil;
        EKSpan span = saved.hasRecurrenceRules ? EKSpanFutureEvents : EKSpanThisEvent;
        if (![ec->_store removeEvent:saved span:span commit:YES error:&error]) {
            if (error != nil) [[NSAlert alertWithError:error] runModal];
            return;
        }
        // Redo: save a fresh copy, then register undo for it.
        [weakUndoManager registerUndoWithTarget:ec handler:^(EventCenter *ec) {
            EKEvent *copy = maker(ec->_store);
            NSError *error = nil;
            if (![ec->_store saveEvent:copy span:EKSpanThisEvent commit:YES error:&error]) {
                if (error != nil) [[NSAlert alertWithError:error] runModal];
                return;
            }
            [ec _registerUndoForNewEvent:copy maker:maker undoManager:weakUndoManager];
        }];
    }];
}

// The fields of an event that undo checks to tell whether it changed
// after Itsycal saved it. The store may normalize saved dates, so
// times are compared to the minute (the date pickers' precision),
// and all-day events by start day only.
- (NSArray *)_undoFingerprintForEvent:(EKEvent *)event {
    id start, end;
    if (event.isAllDay) {
        start = [_cal startOfDayForDate:event.startDate];
        end   = NSNull.null;
    }
    else {
        start = @(floor(event.startDate.timeIntervalSinceReferenceDate / 60));
        end   = @(floor(event.endDate.timeIntervalSinceReferenceDate / 60));
    }
    return @[event.title ?: @"",
             event.calendar.calendarIdentifier ?: @"",
             @(event.isAllDay), start, end];
}

#pragma mark - Private (GCD thread pool)

- (void)_fetchSourcesAndCalendars {
    //os_log(OS_LOG_DEFAULT, " %s", __FUNCTION__);
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSSet *selectedCalendars = [NSSet setWithArray:[defaults arrayForKey:kSelectedCalendars]];

    // Make an array of source titles and calendar info.
    NSMutableArray *sourcesAndCalendars = [NSMutableArray new];
    [self _addCalendarsForEntityType:EKEntityTypeEvent toSourcesAndCalendars:sourcesAndCalendars selectedCalendars:selectedCalendars];
    dispatch_async(_queueIsol2, ^{
        self->_sourcesAndCalendars = [NSArray arrayWithArray:sourcesAndCalendars];
    });
}

- (void)_addCalendarsForEntityType:(EKEntityType)entityType toSourcesAndCalendars:(NSMutableArray *)sourcesAndCalendars selectedCalendars:(NSSet *)selectedCalendars {
    // Get an array of the user's calendars
    // sorted first by source title and then by calendar title.
    NSArray *calendars = [[_store calendarsForEntityType:entityType] sortedArrayUsingComparator:^NSComparisonResult(EKCalendar *cal1, EKCalendar *cal2) {
        if ([cal1.source.sourceIdentifier isEqualToString:cal2.source.sourceIdentifier]) {
            return [cal1.title compare:cal2.title];
        }
        else {
            return [cal1.source.title compare:cal2.source.title];
        }
    }];
    
    NSString *currentSourceTitle = @"";
    for (EKCalendar *calendar in calendars) {
        NSString *calendarSourceTitle = calendar.source.title;
        // (!) Should never hit this case, but MacOS 13 sometimes returns
        // nil for non-iCloud source titles. Use a dummy title instead.
        if (!calendar.source.title) calendarSourceTitle = @"???";
        if (!calendar.color) {
            // Skip calendars where the color is nil.
            // This normally doesn't happen, but there are some
            // edge cases where it does.
            // See: github.com/sfsam/Itsycal/issues/152
            continue;
        }
        if (![calendarSourceTitle isEqualToString:currentSourceTitle]) {
            [sourcesAndCalendars addObject:calendarSourceTitle];
            currentSourceTitle = calendarSourceTitle;
        }
        CalendarInfo *calInfo = [CalendarInfo new];
        calInfo.calendar = calendar;
        calInfo.selected = selectedCalendars ? [selectedCalendars containsObject:calendar.calendarIdentifier] : NO;
        [sourcesAndCalendars addObject:calInfo];
    }
}

- (NSArray *)_validCalendarsForEntityMask:(EKEntityMask)entityMask
{
    // Valid calendars are calendars in
    // _sourcesAndCalendars. They have been filtered to remove
    // calendars where the color is nil.
    // See -_fetchSourcesAndCalendars
    __block NSMutableArray *calendars = [NSMutableArray new];
    dispatch_sync(_queueIsol2, ^{
        for (id obj in self->_sourcesAndCalendars) {
            if ([obj isKindOfClass:[CalendarInfo class]]) {
                CalendarInfo *calInfo = obj;
                if (calInfo.calendar.allowedEntityTypes & entityMask) {
                    [calendars addObject:calInfo.calendar];
                }
            }
        }
    });
    return calendars;
}

// Fetch the dates in [startMoDate, endMoDate) and today that aren't
// cached. Today may be outside the range when the calendar shows another
// month, and the meeting indicator needs today's events. Events are
// queried for each run of consecutive uncached dates, so cached dates
// between runs aren't queried again.
- (void)_fetchEventsWithStartDate:(MoDate)startMoDate endDate:(MoDate)endMoDate today:(MoDate)today clearCache:(BOOL)clearCache
{
    //os_log(OS_LOG_DEFAULT, " %s", __FUNCTION__);
    if (clearCache) {
        _previouslyFetchedDates = [NSMutableIndexSet new];
        _eventsForDate = [NSMutableDictionary new];
    }
    NSMutableIndexSet *notYetFetchedDates = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(startMoDate.julian, endMoDate.julian - startMoDate.julian)];
    [notYetFetchedDates addIndex:today.julian];
    [notYetFetchedDates removeIndexes:_previouslyFetchedDates];
    // Return immediately if we've already fetched all of them.
    if (notYetFetchedDates.count == 0) {
        //os_log(OS_LOG_DEFAULT, "SKIPPING: %@ - %@", NSStringFromMoDate(startMoDate), NSStringFromMoDate(endMoDate));
        return;
    }
    [_previouslyFetchedDates addIndexes:notYetFetchedDates];

    NSMutableDictionary *eventsForDate = [NSMutableDictionary new];
    NSArray *cals = [self _validCalendarsForEntityMask:EKEntityMaskEvent];
    [notYetFetchedDates enumerateRangesUsingBlock:^(NSRange run, BOOL *stop) {
        NSDate *start = MakeNSDateWithDate(MakeGregorian(run.location),   self->_cal);
        NSDate *end   = MakeNSDateWithDate(MakeGregorian(NSMaxRange(run)), self->_cal);
        [self _addEventsWithStartDate:start endDate:end calendars:cals toEventsForDate:eventsForDate];
    }];
    [self _addOrgEntriesForDates:notYetFetchedDates toEventsForDate:eventsForDate];

    // eventsForDate is a dict that maps dates to an array of EventInfo objects.
    // Sort each day's items. See CompareItemsOnDay().
    for (NSDate *date in eventsForDate) {
        [eventsForDate[date] sortUsingComparator:^NSComparisonResult(EventInfo *e1, EventInfo *e2) {
            return CompareItemsOnDay(e1, e2);
        }];
    }

    [_eventsForDate addEntriesFromDictionary:eventsForDate];
    [self _filterEvents];
}

// Add the events in [startDate, endDate) from cals to eventsForDate.
- (void)_addEventsWithStartDate:(NSDate *)startDate endDate:(NSDate *)endDate calendars:(NSArray *)cals toEventsForDate:(NSMutableDictionary *)eventsForDate
{
    NSPredicate *predicate = [_store predicateForEventsWithStartDate:startDate endDate:endDate calendars:cals];
    NSArray *events = [_store eventsMatchingPredicate:predicate];
    
    // Does EKEvent still respond to the private 'participationStatus'
    // selector? Check once instead of risking an NSUndefinedKeyException
    // on every event if a future OS renames or removes it.
    static BOOL participationStatusKeySupported;
    static dispatch_once_t participationStatusOnceToken;
    dispatch_once(&participationStatusOnceToken, ^{
        participationStatusKeySupported = [EKEvent instancesRespondToSelector:NSSelectorFromString(@"participationStatus")];
    });

    // Iterate over events matching startDate/endDate. We will
    // populate a dictionary, eventsForDate, that maps each date
    // to an array of events that fall on that date.
    for (EKEvent *event in events) {
        
        // Skip events the current user has declined.
        // Use 'valueForKey' to get private 'participationStatus' property.
        // This is much faster than accessing the 'attendees' property
        // and then looping over the participants to see if the current
        // user has declined the event.
        if (event.hasAttendees && participationStatusKeySupported &&
            [[event valueForKey:@"participationStatus"] integerValue] == EKParticipantStatusDeclined) {
            continue;
        }
        
        // Iterate through the days this event spans. We only care about
        // days for this event that are between startDate and endDate.
        NSDate *date  = [event.startDate laterDate:startDate];
        NSDate *final = [event.endDate earlierDate:endDate];
        date  = [_cal startOfDayForDate:date];
        while ([date compare:final] == NSOrderedAscending) {
            
            NSDate *nextDate = [_cal dateByAddingUnit:NSCalendarUnitDay value:1 toDate:date options:0];
            nextDate = [_cal startOfDayForDate:nextDate];
            
            // Make an EventInfo object...
            EventInfo *info = [EventInfo new];
            info.event       = event;
            info.date        = date;
            //   isStartDate = (it starts on `date` AND ends not before `nextDate`)
            info.isStartDate = ([_cal isDate:date inSameDayAsDate:event.startDate] &&
                                [event.endDate compare:nextDate] != NSOrderedAscending);
            //   isEndDate   = (it ends on `date` AND starts before `date`)
            info.isEndDate   = ([_cal isDate:date inSameDayAsDate:event.endDate] &&
                                [event.startDate compare:date] == NSOrderedAscending);
            //   isAllDay    = (it's a real all-day event OR
            //                  (it starts before `date` AND ends not before `nextDate`))
            info.isAllDay    = (event.allDay ||
                                ([event.startDate compare:date] == NSOrderedAscending &&
                                 [event.endDate compare:nextDate] != NSOrderedAscending));
            // ...and add it to the array in eventsForDate.
            if (eventsForDate[date] == nil) {
                eventsForDate[date] = [NSMutableArray new];
            }
            [eventsForDate[date] addObject:info];
            
            date = nextDate;
        }
    }
}

- (void)_filterEvents {
    //os_log(OS_LOG_DEFAULT, " %s", __FUNCTION__);
    NSMutableDictionary *filteredEventsForDate = [NSMutableDictionary new];
    NSArray *selectedCalendars = [[NSUserDefaults standardUserDefaults] arrayForKey:kSelectedCalendars];
    for (NSDate *date in _eventsForDate) {
        for (EventInfo *info in _eventsForDate[date]) {
            if (info.orgEntry || [selectedCalendars containsObject:info.item.calendar.calendarIdentifier]) {
                if (filteredEventsForDate[date] == nil) {
                    filteredEventsForDate[date] = [NSMutableArray new];
                }
                // Check if there is a virtual meeting (e.g. Zoom) link.
                // We limit this check to filtered events in an
                // attempt to limit how much text processing we do.
                // Check each EventInfo only once, before it is first
                // published below. After that the main thread may be
                // reading it, so it must not be written again. Store
                // changes trigger a refetch, which creates new EventInfos.
                if (!info.didCheckMeetingURL && info.event) {
                    info.meetingURL = MeetingURLForEvent(info.event);
                    info.didCheckMeetingURL = YES;
                }
                [filteredEventsForDate[date] addObject:info];
            }
        }
    }
    // Notify the delegate from inside the _queueIsol block so the
    // write to _filteredEventsForDate is visible before the delegate
    // reads it back via -filteredEventsForDate.
    dispatch_async(_queueIsol, ^{
        self->_filteredEventsForDate = [filteredEventsForDate copy];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.delegate eventCenterEventsChanged];
        });
    });
}

#pragma mark - Org (emacal)

static NSString *OrgPref(NSString *key, NSString *fallback)
{
    NSString *value = [[NSUserDefaults standardUserDefaults] stringForKey:key];
    return (value.length ? value : fallback).stringByExpandingTildeInPath;
}

NSString *OrgEmacsPath(void)
{
    NSString *pref = [[NSUserDefaults standardUserDefaults] stringForKey:@"EmacalEmacsPath"];
    if (pref.length) return pref.stringByExpandingTildeInPath;
    for (NSString *path in @[@"/opt/homebrew/bin/emacs", @"/usr/local/bin/emacs",
                             @"/Applications/Emacs.app/Contents/MacOS/Emacs", @"/run/current-system/sw/bin/emacs"]) {
        if ([NSFileManager.defaultManager isExecutableFileAtPath:path]) return path;
    }
    return nil;
}

static NSString *OrgDirectory(void)    { return OrgPref(kOrgDirectory, @"~/org"); }
static NSString *OrgExportScript(void) { return OrgPref(@"EmacalExportScript", [NSBundle.mainBundle pathForResource:@"emacal-export" ofType:@"el"]); }

NSColor *OrgColor(void)
{
    return ColorFromHex([NSUserDefaults.standardUserDefaults stringForKey:kOrgColor])
        ?: [NSColor colorWithSRGBRed:0xF4/255.0 green:0xAF/255.0 blue:0xC4/255.0 alpha:1];
}

static NSString *OrgCachePath(void)
{
    NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *dir = [support URLByAppendingPathComponent:@"emacal" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    return [dir URLByAppendingPathComponent:@"agenda.json"].path;
}

static void OrgDirectoryChanged(ConstFSEventStreamRef stream, void *context, size_t count, void *paths, const FSEventStreamEventFlags flags[], const FSEventStreamEventId ids[])
{
    [(__bridge EventCenter *)context performSelector:@selector(_exportOrg)];
}

- (void)_startOrgSource
{
    _orgQueue = dispatch_queue_create("com.mowglii.Itsycal.orgQueue", DISPATCH_QUEUE_SERIAL);
    _orgCalendar = [EKCalendar calendarForEntityType:EKEntityTypeEvent eventStore:_store];
    _orgCalendar.title = @"Org";
    _orgCalendar.color = OrgColor();

    dispatch_async(_orgQueue, ^{
        [self _loadOrgEntriesFromPath:OrgCachePath()];
    });
    [self _watchOrgDirectory];
    [NSUserDefaults.standardUserDefaults addObserver:self forKeyPath:kOrgDirectory options:0 context:NULL];
    [NSUserDefaults.standardUserDefaults addObserver:self forKeyPath:kOrgColor options:0 context:NULL];

    // Habits move to the new day, and edits made while the Mac slept
    // or on another device may not raise file events.
    __weak __typeof(self) weakSelf = self;
    [[NSNotificationCenter defaultCenter] addObserverForName:NSCalendarDayChangedNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
        [weakSelf _exportOrg];
    }];
    _orgTimer = [NSTimer scheduledTimerWithTimeInterval:600 repeats:YES block:^(NSTimer *timer) {
        [weakSelf _exportOrg];
    }];
}

- (void)_stopOrgStream
{
    if (_orgStream) {
        FSEventStreamStop(_orgStream);
        FSEventStreamInvalidate(_orgStream);
        FSEventStreamRelease(_orgStream);
        _orgStream = NULL;
    }
}

- (void)_watchOrgDirectory
{
    [self _stopOrgStream];
    [self _exportOrg];
    // 1s latency coalesces the burst of events from a single save.
    FSEventStreamContext context = {0, (__bridge void *)self, NULL, NULL, NULL};
    _orgStream = FSEventStreamCreate(NULL, OrgDirectoryChanged, &context, (__bridge CFArrayRef)@[OrgDirectory()], kFSEventStreamEventIdSinceNow, 1.0, kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer);
    if (_orgStream) {
        FSEventStreamSetDispatchQueue(_orgStream, dispatch_get_main_queue());
        FSEventStreamStart(_orgStream);
    }
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if ([keyPath isEqualToString:kOrgDirectory]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self _watchOrgDirectory]; });
    }
    else if ([keyPath isEqualToString:kOrgColor]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_orgCalendar.color = OrgColor();
            [self.delegate eventCenterEventsChanged];
        });
    }
}

// Main thread only, so the flags need no lock. Requests made while an
// export runs collapse into one more export when it finishes.
- (void)_exportOrg
{
    if (_orgExportRunning) {
        _orgExportPending = YES;
        return;
    }
    _orgExportRunning = YES;
    dispatch_async(_orgQueue, ^{
        [self _runOrgExport];
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_orgExportRunning = NO;
            if (self->_orgExportPending) {
                self->_orgExportPending = NO;
                [self _exportOrg];
            }
        });
    });
}

// Runs on _orgQueue. Blocks it until emacs exits, so exports never overlap.
- (void)_runOrgExport
{
    NSString *emacs = OrgEmacsPath();
    NSString *script = OrgExportScript();
    if (!emacs || ![NSFileManager.defaultManager fileExistsAtPath:script]) {
        os_log_error(OS_LOG_DEFAULT, "emacal: emacs (%{public}@) or export script (%{public}@) not found", emacs, script);
        return;
    }
    NSString *out = OrgCachePath();
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:emacs];
    task.arguments = @[@"-Q", @"--batch", @"-l", script, out];
    NSMutableDictionary *env = [NSProcessInfo.processInfo.environment mutableCopy];
    env[@"EMACAL_ORG_DIRECTORY"] = OrgDirectory();
    task.environment = env;
    task.standardInput = [NSFileHandle fileHandleWithNullDevice];
    task.standardOutput = [NSFileHandle fileHandleWithNullDevice];
    NSPipe *err = [NSPipe pipe];
    task.standardError = err;
    NSError *error;
    if (![task launchAndReturnError:&error]) {
        os_log_error(OS_LOG_DEFAULT, "emacal: can't launch emacs: %{public}@", error);
        return;
    }
    NSData *errData = [err.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];
    if (task.terminationStatus != 0) {
        os_log_error(OS_LOG_DEFAULT, "emacal: export failed (%d): %{public}@", task.terminationStatus, [[NSString alloc] initWithData:errData encoding:NSUTF8StringEncoding]);
        return;
    }
    [self _loadOrgEntriesFromPath:out];
}

- (void)_loadOrgEntriesFromPath:(NSString *)path
{
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) return;
    NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    NSArray *entries = [json isKindOfClass:[NSDictionary class]] ? json[@"entries"] : nil;
    if (![entries isKindOfClass:[NSArray class]]) return;

    NSMutableDictionary<NSNumber *, NSMutableArray *> *byJulian = [NSMutableDictionary new];
    for (NSDictionary *entry in entries) {
        NSArray *ymd = [entry[@"date"] componentsSeparatedByString:@"-"];
        if (ymd.count != 3) continue;
        MoDate date = MakeDate([ymd[0] integerValue], [ymd[1] integerValue] - 1, [ymd[2] integerValue]);
        NSNumber *key = @(date.julian);
        if (!byJulian[key]) byJulian[key] = [NSMutableArray new];
        [byJulian[key] addObject:entry];
    }
    NSArray *todos = [json[@"todos"] isKindOfClass:[NSArray class]] ? json[@"todos"] : @[];
    dispatch_async(_queueWork, ^{
        self->_orgEntriesByJulian = byJulian;
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_orgTodos = todos;
            [self refetchAll];
        });
    });
}

static NSString *OrgTitle(NSDictionary *entry)
{
    NSString *title = [entry[@"title"] isKindOfClass:[NSString class]] ? entry[@"title"] : @"";
    NSString *todo  = [entry[@"todo"] isKindOfClass:[NSString class]] ? entry[@"todo"] : nil;
    NSString *priority = [entry[@"priority"] isKindOfClass:[NSString class]] ? entry[@"priority"] : nil;
    if (priority) title = [NSString stringWithFormat:@"[#%@] %@", priority, title];
    if (todo) title = [NSString stringWithFormat:@"%@ %@", todo, title];
    if ([entry[@"type"] isEqual:@"deadline"]) title = [title stringByAppendingFormat:@" (%@)", NSLocalizedString(@"deadline", @"Suffix for an Org DEADLINE entry")];
    return title;
}

- (void)_addOrgEntriesForDates:(NSIndexSet *)dates toEventsForDate:(NSMutableDictionary *)eventsForDate
{
    [dates enumerateIndexesUsingBlock:^(NSUInteger julian, BOOL *stop) {
        NSArray *entries = self->_orgEntriesByJulian[@(julian)];
        if (entries.count == 0) return;
        NSDate *day = MakeNSDateWithDate(MakeGregorian(julian), self->_cal);
        NSDate *nextDay = [self->_cal dateByAddingUnit:NSCalendarUnitDay value:1 toDate:day options:0];
        for (NSDictionary *entry in entries) {
            EKEvent *event = [EKEvent eventWithEventStore:self->_store];
            event.calendar = self->_orgCalendar;
            event.title = OrgTitle(entry);
            NSString *time = [entry[@"time"] isKindOfClass:[NSString class]] ? entry[@"time"] : nil;
            NSArray *hm = [time componentsSeparatedByString:@":"];
            if (hm.count == 2) {
                event.allDay = NO;
                event.startDate = [self->_cal dateBySettingHour:[hm[0] integerValue] minute:[hm[1] integerValue] second:0 ofDate:day options:0];
                event.endDate = event.startDate;
            }
            else {
                event.allDay = YES;
                event.startDate = day;
                event.endDate = [nextDay dateByAddingTimeInterval:-1];
            }
            NSMutableArray *notes = [NSMutableArray new];
            if ([entry[@"category"] isKindOfClass:[NSString class]]) [notes addObject:entry[@"category"]];
            if ([entry[@"file"] isKindOfClass:[NSString class]]) [notes addObject:[entry[@"file"] lastPathComponent]];
            NSString *source = [notes componentsJoinedByString:@" · "];
            NSString *body = [entry[@"body"] isKindOfClass:[NSString class]] ? entry[@"body"] : nil;
            event.notes = body.length > 0 ? [NSString stringWithFormat:@"%@\n\n%@", body, source] : source;

            EventInfo *info = [EventInfo new];
            info.event = event;
            info.orgEntry = entry;
            info.date = day;
            info.isAllDay = event.allDay;
            if (eventsForDate[day] == nil) eventsForDate[day] = [NSMutableArray new];
            [eventsForDate[day] addObject:info];
        }
    }];
}

@end

// =========================================================================
// Sorting
// =========================================================================

// The order of items on the same day: all-day items first, then by
// start time. All-day events are sorted by calendar title with real
// all-day events before spanning all-day events.
// Remaining ties go by title, so the order doesn't change between fetches.
static NSComparisonResult CompareItemsOnDay(EventInfo *e1, EventInfo *e2)
{
    NSComparisonResult result;
    if (e1.isRealAllDay && e2.isRealAllDay) {
        result = [e1.item.calendar.title compare:e2.item.calendar.title];
    }
    else if (e1.isRealAllDay && !e2.isRealAllDay) { return NSOrderedAscending; }
    else if (!e1.isRealAllDay && e2.isRealAllDay) { return NSOrderedDescending; }
    else if (e1.isAllDay && e2.isAllDay) { result = [e1.item.calendar.title compare:e2.item.calendar.title];}
    else if (e1.isAllDay) { return NSOrderedAscending;  }
    else if (e2.isAllDay) { return NSOrderedDescending; }
    else {
        result = [e1.startDate compare:e2.startDate];
    }
    return result != NSOrderedSame ? result : [e1.item.title ?: @"" localizedStandardCompare:e2.item.title ?: @""];
}

// =========================================================================
// Undo
// =========================================================================

// Return a block that makes a new, unsaved copy of event, with the
// fields Itsycal's new-event popover sets (see -[EventViewController
// saveEvent:]). The block captures plain values, not EventKit
// objects, because -[EKEventStore reset] discards unsaved objects.
static EventMaker EventMakerForEvent(EKEvent *event)
{
    NSString *title      = event.title;
    NSString *location   = event.location;
    NSURL *URL           = event.URL;
    BOOL allDay          = event.isAllDay;
    NSDate *startDate    = event.startDate;
    NSDate *endDate      = event.endDate;
    NSString *calendarID = event.calendar.calendarIdentifier;
    NSString *notes      = event.notes;
    NSTimeZone *timeZone = event.timeZone;
    EKRecurrenceRule *rule = event.recurrenceRules.firstObject;
    BOOL hasRule = rule != nil;
    EKRecurrenceFrequency frequency = rule.frequency;
    NSInteger interval   = rule.interval;
    NSDate *ruleEndDate  = rule.recurrenceEnd.endDate;
    NSMutableArray<NSNumber *> *alarmOffsets = [NSMutableArray new];
    for (EKAlarm *alarm in event.alarms) {
        [alarmOffsets addObject:@(alarm.relativeOffset)];
    }
    return ^EKEvent *(EKEventStore *store) {
        EKEvent *copy  = [EKEvent eventWithEventStore:store];
        copy.title     = title;
        copy.location  = location;
        copy.URL       = URL;
        copy.allDay    = allDay;
        copy.startDate = startDate;
        copy.endDate   = endDate;
        copy.calendar  = [store calendarWithIdentifier:calendarID];
        copy.notes     = notes;
        // timeZone MUST be nil for an all-day event, and set after allDay.
        copy.timeZone  = timeZone;
        if (hasRule) {
            EKRecurrenceEnd *end = ruleEndDate ? [EKRecurrenceEnd recurrenceEndWithEndDate:ruleEndDate] : nil;
            copy.recurrenceRules = @[[[EKRecurrenceRule alloc] initRecurrenceWithFrequency:frequency interval:interval end:end]];
        }
        // Replace any default alarms with the event's own.
        for (EKAlarm *alarm in copy.alarms) {
            [copy removeAlarm:alarm];
        }
        for (NSNumber *offset in alarmOffsets) {
            [copy addAlarm:[EKAlarm alarmWithRelativeOffset:offset.doubleValue]];
        }
        return copy;
    };
}

// =========================================================================
// Meeting links
// =========================================================================

static BOOL HostIs(NSString *host, NSString *domain)
{
    return [host isEqualToString:domain] || [host hasSuffix:[@"." stringByAppendingString:domain]];
}

// Whether host (lowercased) and path are a Teams meeting join link: a
// work link (teams.microsoft.com) or a personal one (teams.live.com).
static BOOL IsTeamsJoinLink(NSString *host, NSString *path)
{
    return (   (HostIs(host, @"teams.microsoft.com") && ([path hasPrefix:@"/l/meetup-join/"] || [path hasPrefix:@"/meet/"]))
            || (HostIs(host, @"teams.live.com") && [path hasPrefix:@"/meet/"]));
}

// Return the link that a Microsoft Safe Links link wraps, or url
// unchanged if it isn't one. Organizations using Safe Links (Microsoft
// Defender for Office 365) get email with each link rewritten to
// https://<region>.safelinks.protection.outlook.com/?url=<link>&data=...
// so meeting invites they receive have their join links wrapped. Only
// one level is unwrapped, and the link must still pass the checks in
// MeetingURLInText(). Returns url itself (not a copy) when it isn't
// unwrapped, which MeetingURLInText() relies on.
static NSURL *UnwrappedSafeLinksURL(NSURL *url)
{
    if (!HostIs(url.host.lowercaseString ?: @"", @"safelinks.protection.outlook.com")) return url;
    NSURLComponents *components = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    for (NSURLQueryItem *item in components.queryItems) {
        if ([item.name isEqualToString:@"url"]) {
            // NSURLQueryItem's value is already percent-decoded.
            NSURL *wrapped = item.value ? [NSURL URLWithString:item.value] : nil;
            return wrapped ?: url;
        }
    }
    return url;
}

// Return the first virtual meeting (e.g. Zoom) link in text, or nil.
static NSURL *MeetingURLInText(NSString *text)
{
    static NSDataDetector *linkDetector = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        linkDetector = [NSDataDetector dataDetectorWithTypes:NSTextCheckingTypeLink error:NULL];
    });
    __block NSURL *meetingURL = nil;
    [linkDetector enumerateMatchesInString:text options:kNilOptions range:NSMakeRange(0, text.length) usingBlock:^(NSTextCheckingResult * _Nullable result, NSMatchingFlags flags, BOOL * _Nonnull stop) {
        NSURL *url = UnwrappedSafeLinksURL(result.URL);
        // An unwrapped link is opened without the click-time check Safe
        // Links would have done, so it must match a named service; the
        // self-hosted BigBlueButton rule below matches any host.
        BOOL unwrapped = url != result.URL;
        // Match on the URL's host (and scheme, for app-link URIs), not on
        // the raw URL string. A substring check like
        // [link containsString:@"zoom.us/j/"] would also match a hostile
        // link such as https://evil.example/zoom.us/j/123.
        NSString *host   = url.host.lowercaseString ?: @"";
        NSString *path   = url.path ?: @"";
        NSString *scheme = url.scheme.lowercaseString ?: @"";
        BOOL (^hostIs)(NSString *) = ^BOOL(NSString *domain) {
            return HostIs(host, domain);
        };
        BOOL (^hostHasPrefix)(NSString *) = ^BOOL(NSString *prefix) {
            return [host hasPrefix:prefix];
        };
        if (   (   (hostIs(@"zoom.us") || hostIs(@"zoomgov.com"))
                && ([path hasPrefix:@"/j/"] || [path hasPrefix:@"/s/"]
                    || [path hasPrefix:@"/w/"] || [path hasPrefix:@"/my/"]))
            || IsTeamsJoinLink(host, path)
            || hostIs(@"chime.aws")
            || [scheme isEqualToString:@"zoommtg"]
            || [scheme isEqualToString:@"msteams"]
            || [scheme isEqualToString:@"chime"]
            || hostIs(@"meet.google.com")
            || hostIs(@"hangouts.google.com")
            || hostIs(@"webex.com")
            || (hostIs(@"gotomeeting.com") && [path hasPrefix:@"/join"])
            || (hostIs(@"ringcentral.com") && [path hasPrefix:@"/j"])
            || (hostIs(@"bigbluebutton.org") && [path hasPrefix:@"/gl"])
            || (!unwrapped && [scheme isEqualToString:@"https"] && (hostHasPrefix(@"bigbluebutton.") || hostHasPrefix(@"bbb.")))
            || hostIs(@"meet.jit.si")
            || hostIs(@"indigo.collocall.de")
            || hostIs(@"public.senfcall.de")
            || (hostIs(@"facetime.apple.com") && [path hasPrefix:@"/join"])
            || (hostIs(@"workplace.com") && [path hasPrefix:@"/meet"])
            || (hostIs(@"youcanbook.me") && [path hasPrefix:@"/zoom/"])
            || (hostIs(@"vk.com") && [path hasPrefix:@"/call/"])
            || (hostIs(@"max.ru") && [path hasPrefix:@"/joincall/"])
            || (hostIs(@"ktalk.ru") && ![host isEqualToString:@"ktalk.ru"] && url.pathComponents.count == 2)) {
            meetingURL = url;
            *stop = YES;
        }
    }];
    return meetingURL;
}

NSURL *AppLinkForMeetingURL(NSURL *meetingURL)
{
    NSString *link = meetingURL.absoluteString;
    NSString *host = meetingURL.host.lowercaseString ?: @"";
    NSString *path = meetingURL.path ?: @"";
    NSURL *appLink = nil;
    // Personal Zoom links (/my/) are left as is; the rewrite below
    // doesn't handle them and would produce a broken app link.
    if (   (HostIs(host, @"zoom.us") || HostIs(host, @"zoomgov.com"))
        && ([path hasPrefix:@"/j/"] || [path hasPrefix:@"/s/"] || [path hasPrefix:@"/w/"])) {
        // Test if user has the Zoom app and, if so, create a Zoom app link.
        if ([NSWorkspace.sharedWorkspace URLForApplicationToOpenURL:[NSURL URLWithString:@"zoommtg://"]]) {
            link = [link stringByReplacingOccurrencesOfString:@"https://" withString:@"zoommtg://"];
            link = [link stringByReplacingOccurrencesOfString:@"?" withString:@"&"];
            link = [link stringByReplacingOccurrencesOfString:@"/j/" withString:@"/join?confno="];
            link = [link stringByReplacingOccurrencesOfString:@"/s/" withString:@"/join?confno="];
            link = [link stringByReplacingOccurrencesOfString:@"/w/" withString:@"/join?confno="];
            appLink = [NSURL URLWithString:link];
        }
    }
    else if (IsTeamsJoinLink(host, path)) {
        // Test if user has the Teams app and, if so, create a Teams app link.
        if ([NSWorkspace.sharedWorkspace URLForApplicationToOpenURL:[NSURL URLWithString:@"msteams://"]]) {
            // Work links become host-less (msteams:/l/..., msteams:/meet/...),
            // the form Microsoft's browser join page uses; new Teams for Mac
            // can ignore msteams://teams.microsoft.com/.... Personal links
            // keep their host (msteams://teams.live.com/meet/...), which
            // says the meeting is personal. NSURLComponents keeps the path
            // and query percent-encoded as they were.
            NSURLComponents *components = [NSURLComponents componentsWithURL:meetingURL resolvingAgainstBaseURL:NO];
            components.scheme = @"msteams";
            components.user = nil;
            components.password = nil;
            components.port = nil;
            if (HostIs(host, @"teams.microsoft.com")) components.host = nil;
            appLink = components.URL;
        }
    }
    else if (HostIs(host, @"chime.aws")) {
        // Test if user has the Chime app, and if so, create a Chime app link.
        if ([NSWorkspace.sharedWorkspace URLForApplicationToOpenURL:[NSURL URLWithString:@"chime://"]]) {
            link = [link stringByReplacingOccurrencesOfString:@"https://chime.aws/" withString:@"chime://meeting?pin="];
            appLink = [NSURL URLWithString:link];
        }
    }
    return appLink ?: meetingURL;
}

static NSURL *MeetingURLForEvent(EKEvent *event)
{
    NSURL *meetingURL = nil;
    if (event.location) meetingURL = MeetingURLInText(event.location);
    if (!meetingURL && event.URL) meetingURL = MeetingURLInText(event.URL.absoluteString);
    if (!meetingURL && event.hasNotes && event.notes) meetingURL = MeetingURLInText(event.notes);
    return meetingURL;
}
