#import "SovereignFiles.h"
#import <Photos/Photos.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

// Nothing else is ever in here, so all of it can go at the next launch.
static NSURL *sovFolder(void) {
    NSURL *f = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:@"sovereign-files" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:f withIntermediateDirectories:YES attributes:nil error:nil];
    return f;
}

@implementation SovDownload {
    NSURLSession *_session;
    NSProgress *_all;
    NSTimer *_look;
    BOOL _over;
}

// "Not found" is a page as well, and nobody wants that in Photos.
static BOOL sovIsMedia(NSURLResponse *r) {
    NSInteger status = [r isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)r).statusCode : 200;
    NSString *type = r.MIMEType.lowercaseString;
    return status / 100 == 2 && ![type hasPrefix:@"text/"] && ![type hasSuffix:@"json"];
}

+ (instancetype)get:(NSArray<NSURL *> *)addresses extension:(NSString *)extension part:(void (^)(double))part done:(void (^)(NSArray<NSURL *> *))done {
    SovDownload *me = [self new];
    NSURLSessionConfiguration *how = NSURLSessionConfiguration.defaultSessionConfiguration;
    how.timeoutIntervalForRequest = 30;
    how.URLCache = nil;
    me->_session = [NSURLSession sessionWithConfiguration:how];
    me->_all = [NSProgress discreteProgressWithTotalUnitCount:MAX(addresses.count, 1)];
    NSMutableDictionary<NSNumber *, NSURL *> *came = [NSMutableDictionary dictionary];
    NSURL *folder = sovFolder();
    dispatch_group_t wait = dispatch_group_create();
    [addresses enumerateObjectsUsingBlock:^(NSURL *address, NSUInteger i, BOOL *stop) {
        dispatch_group_enter(wait);
        NSURLSessionDownloadTask *t = [me->_session downloadTaskWithURL:address completionHandler:^(NSURL *at, NSURLResponse *r, NSError *e) {
            // It is gone when this block returns, so it is moved here and not later.
            NSURL *to = [[folder URLByAppendingPathComponent:NSUUID.UUID.UUIDString] URLByAppendingPathExtension:extension];
            if (at && !e && sovIsMedia(r) && [NSFileManager.defaultManager moveItemAtURL:at toURL:to error:nil]) @synchronized (came) { came[@(i)] = to; }
            dispatch_group_leave(wait);
        }];
        [me->_all addChild:t.progress withPendingUnitCount:1];
        [t resume];
    }];
    if (part) {
        me->_look = [NSTimer timerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *t) { part(MIN(MAX(me->_all.fractionCompleted, 0), 1)); }];
        [NSRunLoop.mainRunLoop addTimer:me->_look forMode:NSRunLoopCommonModes];
    }
    dispatch_group_notify(wait, dispatch_get_main_queue(), ^{             // holds on to me until then
        if (me->_over) return;
        [me p_end];
        NSMutableArray *files = [NSMutableArray array];
        for (NSUInteger i = 0; i < addresses.count; i++) if (came[@(i)]) [files addObject:came[@(i)]];
        if (done) done(files.count ? files : nil);
    });
    return me;
}
- (void)p_end {
    _over = YES;
    [_look invalidate];
    _look = nil;
    [_session finishTasksAndInvalidate];
}
- (void)cancel {
    if (_over) return;
    [self p_end];
    [_session invalidateAndCancel];
}
@end

@implementation SovereignFiles

+ (void)keep:(NSArray<NSURL *> *)files then:(void (^)(NSString *))then {
    void (^say)(NSString *) = ^(NSString *problem) { dispatch_async(dispatch_get_main_queue(), ^{ if (then) then(problem); }); };
    // Only to add. Sovereign never sees what else is in there.
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:^(PHAuthorizationStatus status) {
        if (status != PHAuthorizationStatusAuthorized && status != PHAuthorizationStatusLimited) { say(@"Allow TikTok to use Photos in the Settings app"); return; }
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
            for (NSURL *f in files) {
                BOOL film = [[UTType typeWithFilenameExtension:f.pathExtension] conformsToType:UTTypeMovie];
                PHAssetResourceCreationOptions *how = [PHAssetResourceCreationOptions new];
                how.originalFilename = f.lastPathComponent;
                how.shouldMoveFile = YES;
                [[PHAssetCreationRequest creationRequestForAsset] addResourceWithType:film ? PHAssetResourceTypeVideo : PHAssetResourceTypePhoto fileURL:f options:how];
            }
        } completionHandler:^(BOOL ok, NSError *e) { say(ok ? nil : @"Couldn\u2019t save it to Photos"); }];
    }];
}

+ (void)share:(NSArray *)things from:(UIViewController *)from {
    if (!things.count || !from) return;
    UIActivityViewController *sheet = [[UIActivityViewController alloc] initWithActivityItems:things applicationActivities:nil];
    UIPopoverPresentationController *at = sheet.popoverPresentationController;           // on an iPad it has to come from somewhere
    at.sourceView = from.view;
    at.sourceRect = CGRectMake(CGRectGetMidX(from.view.bounds), CGRectGetMidY(from.view.bounds), 0, 0);
    at.permittedArrowDirections = 0;
    [from presentViewController:sheet animated:YES completion:nil];
}

+ (NSURL *)file:(NSData *)data as:(NSString *)name {
    // A folder each, so two can have the same name in the share sheet.
    NSURL *in = [sovFolder() URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES], *to = [in URLByAppendingPathComponent:name];
    [NSFileManager.defaultManager createDirectoryAtURL:in withIntermediateDirectories:YES attributes:nil error:nil];
    return data.length && [data writeToURL:to atomically:YES] ? to : nil;
}

+ (void)tidy {
    NSURL *old = sovFolder();
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ [NSFileManager.defaultManager removeItemAtURL:old error:nil]; });
}
@end
