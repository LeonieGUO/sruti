#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>
#import <Speech/Speech.h>

typedef NS_ENUM(NSInteger, SrutiMode) {
    SrutiModeAssistant = 0, // 智能對話・語音指令
    SrutiModeDictate   = 1  // Typeless 聽寫去口癖潤飾
};

static NSString *SrutiModeDisplayName(SrutiMode mode) {
    return mode == SrutiModeDictate ? @"Typeless 聽寫" : @"智能對話・指令";
}

// MARK: - Config

@interface SrutiConfig : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) NSString *ollamaBaseURL;
@property (nonatomic, copy) NSString *modelName;
@property (nonatomic, assign) SrutiMode mode;
@property (nonatomic, copy) NSString *localeIdentifier;
@property (nonatomic, assign) BOOL speakReplies;
@property (nonatomic, assign) BOOL autoPaste;
@property (nonatomic, assign) BOOL enableThinking;
@property (nonatomic, readonly) NSURL *obsidianInboxURL;
@end

@implementation SrutiConfig
+ (instancetype)shared {
    static SrutiConfig *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[SrutiConfig alloc] init]; });
    return inst;
}
- (NSString *)ollamaBaseURL {
    NSString *env = NSProcessInfo.processInfo.environment[@"OLLAMA_HOST"];
    if (env.length > 0) {
        return [env stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
    }
    return @"http://127.0.0.1:11434";
}
- (NSString *)modelName {
    return [NSUserDefaults.standardUserDefaults stringForKey:@"sruti.model"] ?: @"gemma4:e2b-it-q4_K_M";
}
- (void)setModelName:(NSString *)modelName {
    [NSUserDefaults.standardUserDefaults setObject:modelName forKey:@"sruti.model"];
}
- (SrutiMode)mode {
    return (SrutiMode)[NSUserDefaults.standardUserDefaults integerForKey:@"sruti.mode"];
}
- (void)setMode:(SrutiMode)mode {
    [NSUserDefaults.standardUserDefaults setInteger:mode forKey:@"sruti.mode"];
}
- (NSString *)localeIdentifier {
    return [NSUserDefaults.standardUserDefaults stringForKey:@"sruti.locale"] ?: @"zh-TW";
}
- (void)setLocaleIdentifier:(NSString *)localeIdentifier {
    [NSUserDefaults.standardUserDefaults setObject:localeIdentifier forKey:@"sruti.locale"];
}
- (BOOL)speakReplies {
    id v = [NSUserDefaults.standardUserDefaults objectForKey:@"sruti.speakReplies"];
    return v ? [v boolValue] : YES;
}
- (void)setSpeakReplies:(BOOL)speakReplies {
    [NSUserDefaults.standardUserDefaults setBool:speakReplies forKey:@"sruti.speakReplies"];
}
- (BOOL)autoPaste {
    id v = [NSUserDefaults.standardUserDefaults objectForKey:@"sruti.autoPaste"];
    return v ? [v boolValue] : YES;
}
- (void)setAutoPaste:(BOOL)autoPaste {
    [NSUserDefaults.standardUserDefaults setBool:autoPaste forKey:@"sruti.autoPaste"];
}
- (BOOL)enableThinking {
    return [NSUserDefaults.standardUserDefaults boolForKey:@"sruti.enableThinking"];
}
- (void)setEnableThinking:(BOOL)enableThinking {
    [NSUserDefaults.standardUserDefaults setBool:enableThinking forKey:@"sruti.enableThinking"];
}
- (NSURL *)obsidianInboxURL {
    NSURL *home = NSFileManager.defaultManager.homeDirectoryForCurrentUser;
    NSString *custom = NSProcessInfo.processInfo.environment[@"OBSIDIAN_VAULT"];
    if (custom.length > 0) {
        return [[NSURL fileURLWithPath:custom] URLByAppendingPathComponent:@"Inbox" isDirectory:YES];
    }
    NSURL *obsJson = [home URLByAppendingPathComponent:@"Library/Application Support/obsidian/obsidian.json"];
    NSData *data = [NSData dataWithContentsOfURL:obsJson];
    if (data) {
        NSDictionary *obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSDictionary *vaults = [obj isKindOfClass:[NSDictionary class]] ? obj[@"vaults"] : nil;
        if ([vaults isKindOfClass:[NSDictionary class]]) {
            NSString *picked = nil;
            for (NSDictionary *v in vaults.allValues) {
                if ([v isKindOfClass:[NSDictionary class]] && [v[@"path"] isKindOfClass:[NSString class]]) {
                    if ([v[@"open"] boolValue]) { picked = v[@"path"]; break; }
                    if (!picked) picked = v[@"path"];
                }
            }
            if (picked.length > 0) {
                return [[NSURL fileURLWithPath:picked] URLByAppendingPathComponent:@"Inbox" isDirectory:YES];
            }
        }
    }
    return [home URLByAppendingPathComponent:@"Documents/Obsidian/Inbox" isDirectory:YES];
}
@end

// MARK: - Carbon Global HotKey Manager

@interface SrutiHotKeyManager : NSObject
@property (nonatomic, copy) void (^onTrigger)(UInt32 hotKeyId);
- (void)registerHotKeys;
@end

static OSStatus SrutiHotKeyCallback(EventHandlerCallRef nextHandler, EventRef theEvent, void *userData) {
    (void)nextHandler;
    EventHotKeyID hkID;
    if (GetEventParameter(theEvent, kEventParamDirectObject, typeEventHotKeyID, NULL, sizeof(hkID), NULL, &hkID) == noErr) {
        SrutiHotKeyManager *mgr = (__bridge SrutiHotKeyManager *)userData;
        UInt32 identifier = hkID.id;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (mgr.onTrigger) mgr.onTrigger(identifier);
        });
    }
    return noErr;
}

@implementation SrutiHotKeyManager {
    EventHandlerRef _handlerRef;
    EventHotKeyRef _refs[3];
}
- (void)registerHotKeys {
    EventTypeSpec spec = { kEventClassKeyboard, kEventHotKeyPressed };
    InstallApplicationEventHandler(&SrutiHotKeyCallback, 1, &spec, (__bridge void *)self, &_handlerRef);
    OSType sig = 'SRUT';
    EventHotKeyID id1 = { sig, 1 }; // Option + Space
    EventHotKeyID id2 = { sig, 2 }; // Option + Shift + Space
    EventHotKeyID id3 = { sig, 3 }; // Option + Command + Space
    RegisterEventHotKey(kVK_Space, optionKey, id1, GetApplicationEventTarget(), 0, &_refs[0]);
    RegisterEventHotKey(kVK_Space, optionKey | shiftKey, id2, GetApplicationEventTarget(), 0, &_refs[1]);
    RegisterEventHotKey(kVK_Space, optionKey | cmdKey, id3, GetApplicationEventTarget(), 0, &_refs[2]);
}
- (void)dealloc {
    for (int i = 0; i < 3; i++) {
        if (_refs[i]) UnregisterEventHotKey(_refs[i]);
    }
    if (_handlerRef) RemoveEventHandler(_handlerRef);
}
@end

// MARK: - Apple Speech Capture Controller

@interface SrutiSpeechController : NSObject
@property (nonatomic, readonly) BOOL isListening;
@property (nonatomic, copy) void (^onPartial)(NSString *text);
@property (nonatomic, copy) void (^onFinal)(NSString *text);
@property (nonatomic, copy) void (^onError)(NSString *message);
- (void)requestPermissions:(void (^)(BOOL granted, NSString *errorMessage))completion;
- (void)startListeningWithLocale:(NSString *)localeId autoStopOnSilence:(BOOL)autoStop;
- (void)stopAndFinish;
- (void)cancel;
@end

@implementation SrutiSpeechController {
    AVAudioEngine *_audioEngine;
    SFSpeechAudioBufferRecognitionRequest *_request;
    SFSpeechRecognitionTask *_task;
    SFSpeechRecognizer *_recognizer;
    NSTimer *_silenceTimer;
    NSString *_lastTranscript;
    BOOL _hasReceivedSpeech;
    BOOL _isListening;
}
- (instancetype)init {
    self = [super init];
    if (self) {
        _audioEngine = [[AVAudioEngine alloc] init];
        _lastTranscript = @"";
    }
    return self;
}
- (BOOL)isListening { return _isListening; }

- (void)requestPermissions:(void (^)(BOOL, NSString *))completion {
    [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus status) {
        if (status != SFSpeechRecognizerAuthorizationStatusAuthorized) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(NO, @"請在「系統設定 → 隱私權與安全性 → 語音辨識」允許 Śruti。");
            });
            return;
        }
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL granted) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (granted) completion(YES, nil);
                else completion(NO, @"請在「系統設定 → 隱私權與安全性 → 麥克風」允許 Śruti。");
            });
        }];
    }];
}

- (void)startListeningWithLocale:(NSString *)localeId autoStopOnSilence:(BOOL)autoStop {
    [self stopInternalEmitFinal:NO];
    _lastTranscript = @"";
    _hasReceivedSpeech = NO;

    NSLocale *locale = [NSLocale localeWithLocaleIdentifier:localeId];
    _recognizer = [[SFSpeechRecognizer alloc] initWithLocale:locale];
    if (!_recognizer || !_recognizer.isAvailable) {
        if (self.onError) self.onError([NSString stringWithFormat:@"無法啟動「%@」語音辨識，請確認系統聽寫已開啟。", localeId]);
        return;
    }

    _request = [[SFSpeechAudioBufferRecognitionRequest alloc] init];
    _request.shouldReportPartialResults = YES;
    if (@available(macOS 13.0, *)) {
        _request.addsPunctuation = YES;
    }
    if (_recognizer.supportsOnDeviceRecognition) {
        _request.requiresOnDeviceRecognition = YES;
    }

    AVAudioInputNode *inputNode = _audioEngine.inputNode;
    AVAudioFormat *format = [inputNode outputFormatForBus:0];
    [inputNode removeTapOnBus:0];
    __weak typeof(self) weakSelf = self;
    [inputNode installTapOnBus:0 bufferSize:1024 format:format block:^(AVAudioPCMBuffer *buffer, AVAudioTime *when) {
        (void)when;
        __strong typeof(weakSelf) s = weakSelf;
        if (s && s->_request) {
            [s->_request appendAudioPCMBuffer:buffer];
        }
    }];

    [_audioEngine prepare];
    NSError *err = nil;
    if (![_audioEngine startAndReturnError:&err]) {
        if (self.onError) self.onError([NSString stringWithFormat:@"無法啟動麥克風：%@", err.localizedDescription]);
        return;
    }

    _isListening = YES;
    [[NSSound soundNamed:@"Tink"] play];

    _task = [_recognizer recognitionTaskWithRequest:_request resultHandler:^(SFSpeechRecognitionResult *result, NSError *error) {
        __strong typeof(weakSelf) s = weakSelf;
        if (!s || !s->_isListening) return;

        if (result) {
            NSString *txt = [result.bestTranscription.formattedString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (txt.length > 0) {
                s->_lastTranscript = txt;
                s->_hasReceivedSpeech = YES;
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (s.onPartial) s.onPartial(txt);
                    if (autoStop) [s resetSilenceTimer:2.2];
                });
            }
            if (result.isFinal) {
                dispatch_async(dispatch_get_main_queue(), ^{ [s stopAndFinish]; });
            }
        }
        if (error) {
            if (error.code == 216 || error.code == 1110) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (s->_hasReceivedSpeech) {
                    [s stopAndFinish];
                } else {
                    [s stopInternalEmitFinal:NO];
                    if (s.onError) s.onError([NSString stringWithFormat:@"語音辨識中斷：%@", error.localizedDescription]);
                }
            });
        }
    }];
}

- (void)resetSilenceTimer:(NSTimeInterval)sec {
    [_silenceTimer invalidate];
    __weak typeof(self) weakSelf = self;
    _silenceTimer = [NSTimer scheduledTimerWithTimeInterval:sec repeats:NO block:^(NSTimer *t) {
        (void)t;
        [weakSelf stopAndFinish];
    }];
}

- (void)stopAndFinish {
    if (!_isListening) return;
    [self stopInternalEmitFinal:YES];
}

- (void)cancel {
    [self stopInternalEmitFinal:NO];
}

- (void)stopInternalEmitFinal:(BOOL)emit {
    [_silenceTimer invalidate];
    _silenceTimer = nil;
    NSString *captured = [_lastTranscript stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    BOOL wasListening = _isListening;
    _isListening = NO;

    if (_audioEngine.isRunning) {
        [_audioEngine stop];
        [_audioEngine.inputNode removeTapOnBus:0];
    }
    [_request endAudio];
    _request = nil;
    [_task cancel];
    _task = nil;

    if (wasListening && emit) {
        [[NSSound soundNamed:@"Pop"] play];
        if (self.onFinal) self.onFinal(captured);
    }
}
@end

// MARK: - Ollama Streaming Client

@interface SrutiOllamaClient : NSObject <NSURLSessionDataDelegate>
- (void)checkHealth:(void (^)(BOOL ok, NSArray<NSString *> *models))completion;
- (void)streamChatWithMessages:(NSArray<NSDictionary *> *)messages
                         model:(NSString *)model
                         think:(BOOL)think
                       onDelta:(void (^)(NSString *chunk))onDelta
                    onComplete:(void (^)(NSString *fullText, NSError *error))onComplete;
- (void)cancel;
@end

@implementation SrutiOllamaClient {
    NSURLSession *_session;
    NSURLSessionDataTask *_task;
    NSMutableData *_lineBuffer;
    NSMutableString *_accumulated;
    void (^_onDelta)(NSString *);
    void (^_onComplete)(NSString *, NSError *);
}

- (void)checkHealth:(void (^)(BOOL, NSArray<NSString *> *))completion {
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@/api/tags", SrutiConfig.shared.ollamaBaseURL]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:2.5];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSHTTPURLResponse *http = [resp isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)resp : nil;
        if (err || !data || http.statusCode != 200) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(NO, @[]); });
            return;
        }
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSArray *models = [json isKindOfClass:[NSDictionary class]] ? json[@"models"] : nil;
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        if ([models isKindOfClass:[NSArray class]]) {
            for (NSDictionary *m in models) {
                if ([m isKindOfClass:[NSDictionary class]] && [m[@"name"] isKindOfClass:[NSString class]]) {
                    [names addObject:m[@"name"]];
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ completion(YES, names); });
    }] resume];
}

- (void)cancel {
    [_task cancel];
    _task = nil;
}

- (void)streamChatWithMessages:(NSArray<NSDictionary *> *)messages
                         model:(NSString *)model
                         think:(BOOL)think
                       onDelta:(void (^)(NSString *))onDelta
                    onComplete:(void (^)(NSString *, NSError *))onComplete {
    [self cancel];
    _lineBuffer = [NSMutableData data];
    _accumulated = [NSMutableString string];
    _onDelta = [onDelta copy];
    _onComplete = [onComplete copy];

    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@/api/chat", SrutiConfig.shared.ollamaBaseURL]];
    NSDictionary *body = @{
        @"model": model,
        @"messages": messages,
        @"stream": @YES,
        @"think": @(think),
        @"options": @{ @"temperature": @0.25 }
    };
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:180.0];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];

    [_session invalidateAndCancel];
    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
    cfg.timeoutIntervalForRequest = 180.0;
    cfg.timeoutIntervalForResource = 300.0;
    _session = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:nil];
    _task = [_session dataTaskWithRequest:req];
    [_task resume];
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
    (void)session; (void)dataTask;
    [_lineBuffer appendData:data];
    NSData *nl = [NSData dataWithBytes:"\n" length:1];
    while (YES) {
        NSRange r = [_lineBuffer rangeOfData:nl options:0 range:NSMakeRange(0, _lineBuffer.length)];
        if (r.location == NSNotFound) break;
        NSData *line = [_lineBuffer subdataWithRange:NSMakeRange(0, r.location)];
        [_lineBuffer replaceBytesInRange:NSMakeRange(0, r.location + 1) withBytes:NULL length:0];
        if (line.length == 0) continue;
        NSDictionary *obj = [NSJSONSerialization JSONObjectWithData:line options:0 error:nil];
        if (![obj isKindOfClass:[NSDictionary class]]) continue;
        if ([obj[@"error"] isKindOfClass:[NSString class]]) {
            NSString *errStr = obj[@"error"];
            void (^cb)(NSString *, NSError *) = _onComplete;
            _onComplete = nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (cb) cb(nil, [NSError errorWithDomain:@"Ollama" code:-2 userInfo:@{NSLocalizedDescriptionKey: errStr}]);
            });
            return;
        }
        NSDictionary *msg = [obj[@"message"] isKindOfClass:[NSDictionary class]] ? obj[@"message"] : nil;
        NSString *chunk = [msg[@"content"] isKindOfClass:[NSString class]] ? msg[@"content"] : nil;
        if (chunk.length > 0) {
            [_accumulated appendString:chunk];
            void (^deltaCb)(NSString *) = _onDelta;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (deltaCb) deltaCb(chunk);
            });
        }
    }
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    (void)session; (void)task;
    void (^cb)(NSString *, NSError *) = _onComplete;
    _onComplete = nil;
    NSString *finalText = [[_accumulated copy] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!cb) return;
        if (error) {
            if (error.code == NSURLErrorCancelled) return;
            cb(nil, error);
        } else {
            cb(finalText, nil);
        }
    });
}
@end

// MARK: - Voice Speaker

@interface SrutiSpeaker : NSObject <AVSpeechSynthesizerDelegate>
@property (nonatomic, copy) void (^onStateChange)(BOOL speaking);
- (void)speak:(NSString *)text;
- (void)stop;
@end

@implementation SrutiSpeaker {
    AVSpeechSynthesizer *_synth;
}
- (instancetype)init {
    self = [super init];
    if (self) {
        _synth = [[AVSpeechSynthesizer alloc] init];
        _synth.delegate = self;
    }
    return self;
}
- (void)speak:(NSString *)text {
    [self stop];
    if (text.length == 0) return;
    NSRegularExpression *codeRe = [NSRegularExpression regularExpressionWithPattern:@"```[\\s\\S]*?```" options:0 error:nil];
    NSString *s1 = [codeRe stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0, text.length) withTemplate:@"程式碼已顯示在畫面上。"];
    NSRegularExpression *mdRe = [NSRegularExpression regularExpressionWithPattern:@"[#*`_>]" options:0 error:nil];
    NSString *cleaned = [[mdRe stringByReplacingMatchesInString:s1 options:0 range:NSMakeRange(0, s1.length) withTemplate:@""]
                         stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (cleaned.length == 0) return;

    AVSpeechUtterance *utt = [AVSpeechUtterance speechUtteranceWithString:cleaned];
    NSUInteger cjk = 0;
    for (NSUInteger i = 0; i < cleaned.length; i++) {
        unichar c = [cleaned characterAtIndex:i];
        if (c >= 0x4E00 && c <= 0x9FFF) cjk++;
    }
    if (cjk > cleaned.length / 5) {
        utt.voice = [AVSpeechSynthesisVoice voiceWithLanguage:@"zh-TW"] ?: [AVSpeechSynthesisVoice voiceWithLanguage:@"zh-CN"];
    } else {
        utt.voice = [AVSpeechSynthesisVoice voiceWithLanguage:SrutiConfig.shared.localeIdentifier] ?: [AVSpeechSynthesisVoice voiceWithLanguage:@"en-US"];
    }
    utt.rate = AVSpeechUtteranceDefaultSpeechRate * 1.04;
    if (self.onStateChange) self.onStateChange(YES);
    [_synth speakUtterance:utt];
}
- (void)stop {
    if (_synth.isSpeaking) [_synth stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    if (self.onStateChange) self.onStateChange(NO);
}
- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer didFinishSpeechUtterance:(AVSpeechUtterance *)utterance {
    (void)synthesizer; (void)utterance;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.onStateChange) self.onStateChange(NO);
    });
}
@end

// MARK: - Floating Non-Activating Obsidian Glass HUD Panel

@interface SrutiHUDPanel : NSPanel <NSTextFieldDelegate>
@property (nonatomic, copy) void (^onMicToggle)(void);
@property (nonatomic, copy) void (^onSubmitText)(NSString *text);
@property (nonatomic, copy) void (^onStopSpeaking)(void);
@property (nonatomic, copy) void (^onCopy)(void);
@property (nonatomic, copy) void (^onSaveObsidian)(void);
@property (nonatomic, copy) void (^onClear)(void);
@property (nonatomic, copy) void (^onClose)(void);

- (void)setStatus:(NSString *)text color:(NSColor *)color listening:(BOOL)listening;
- (void)setTranscript:(NSString *)text;
- (void)setResponse:(NSString *)text;
- (void)appendResponse:(NSString *)chunk;
- (void)setSpeaking:(BOOL)speaking;
- (NSString *)currentResponseText;
@end

@implementation SrutiHUDPanel {
    NSView *_statusDot;
    NSTextField *_statusLabel;
    NSTextField *_modeBadge;
    NSTextField *_transcriptLabel;
    NSTextView *_responseTextView;
    NSTextField *_inputField;
    NSButton *_micButton;
    NSButton *_stopSpeakButton;
    NSColor *_goldAccent;
}

- (instancetype)init {
    CGFloat w = 530.0, h = 345.0;
    NSRect sf = NSScreen.mainScreen ? NSScreen.mainScreen.visibleFrame : NSMakeRect(0, 0, 1440, 900);
    NSRect rect = NSMakeRect(NSMidX(sf) - w / 2.0, NSMinY(sf) + 90.0, w, h);
    self = [super initWithContentRect:rect
                            styleMask:(NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskTitled | NSWindowStyleMaskFullSizeContentView)
                              backing:NSBackingStoreBuffered
                                defer:NO];
    if (self) {
        _goldAccent = [NSColor colorWithCalibratedRed:0.84 green:0.67 blue:0.34 alpha:1.0];
        self.floatingPanel = YES;
        self.level = NSFloatingWindowLevel;
        self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
        self.titleVisibility = NSWindowTitleHidden;
        self.titlebarAppearsTransparent = YES;
        self.movableByWindowBackground = YES;
        self.backgroundColor = NSColor.clearColor;
        self.opaque = NO;
        self.hasShadow = YES;
        self.hidesOnDeactivate = NO;
        [self buildUI];
    }
    return self;
}

- (BOOL)canBecomeKeyWindow { return YES; }

- (NSButton *)makeButton:(NSString *)title symbol:(NSString *)sym tint:(NSColor *)tint action:(SEL)sel {
    NSButton *b = [[NSButton alloc] init];
    b.title = title;
    b.image = [NSImage imageWithSystemSymbolName:sym accessibilityDescription:title];
    b.imagePosition = NSImageLeading;
    b.bezelStyle = NSBezelStyleRounded;
    b.controlSize = NSControlSizeSmall;
    b.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium];
    b.contentTintColor = tint;
    b.target = self;
    b.action = sel;
    return b;
}

- (void)buildUI {
    NSVisualEffectView *visual = [[NSVisualEffectView alloc] initWithFrame:self.contentView.bounds];
    visual.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    visual.material = NSVisualEffectMaterialHUDWindow;
    visual.state = NSVisualEffectStateActive;
    visual.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    visual.wantsLayer = YES;
    visual.layer.cornerRadius = 18.0;
    visual.layer.masksToBounds = YES;
    visual.layer.borderWidth = 1.0;
    visual.layer.borderColor = [NSColor colorWithCalibratedWhite:1.0 alpha:0.15].CGColor;
    self.contentView = visual;

    NSTextField *titleLbl = [NSTextField labelWithString:@"Śruti"];
    titleLbl.font = [NSFont systemFontOfSize:15.5 weight:NSFontWeightSemibold];
    titleLbl.textColor = _goldAccent;

    NSTextField *devLbl = [NSTextField labelWithString:@"श्रुति"];
    devLbl.font = [NSFont systemFontOfSize:12.0 weight:NSFontWeightRegular];
    devLbl.textColor = [NSColor colorWithCalibratedWhite:1.0 alpha:0.45];

    _modeBadge = [NSTextField labelWithString:[NSString stringWithFormat:@" %@ ", SrutiModeDisplayName(SrutiConfig.shared.mode)]];
    _modeBadge.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightMedium];
    _modeBadge.textColor = [NSColor colorWithCalibratedWhite:0.92 alpha:0.9];
    _modeBadge.wantsLayer = YES;
    _modeBadge.layer.backgroundColor = [NSColor colorWithCalibratedWhite:1.0 alpha:0.10].CGColor;
    _modeBadge.layer.cornerRadius = 6.0;

    _statusDot = [[NSView alloc] init];
    _statusDot.wantsLayer = YES;
    _statusDot.layer.cornerRadius = 4.5;
    _statusDot.layer.backgroundColor = NSColor.systemGreenColor.CGColor;
    _statusDot.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [_statusDot.widthAnchor constraintEqualToConstant:9.0],
        [_statusDot.heightAnchor constraintEqualToConstant:9.0]
    ]];

    _statusLabel = [NSTextField labelWithString:@"就緒 · 按 ⌥Space 說話"];
    _statusLabel.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium];
    _statusLabel.textColor = [NSColor colorWithCalibratedWhite:0.86 alpha:0.92];
    _statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    NSButton *closeBtn = [[NSButton alloc] init];
    closeBtn.bordered = NO;
    closeBtn.image = [NSImage imageWithSystemSymbolName:@"xmark.circle.fill" accessibilityDescription:@"關閉"];
    closeBtn.contentTintColor = [NSColor colorWithCalibratedWhite:0.75 alpha:0.85];
    closeBtn.target = self;
    closeBtn.action = @selector(handleClose);

    NSView *spacer1 = [[NSView alloc] init];
    NSStackView *header = [NSStackView stackViewWithViews:@[titleLbl, devLbl, _modeBadge, _statusDot, _statusLabel, spacer1, closeBtn]];
    header.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    header.alignment = NSLayoutAttributeCenterY;
    header.spacing = 7.0;
    header.translatesAutoresizingMaskIntoConstraints = NO;

    _transcriptLabel = [NSTextField wrappingLabelWithString:@""];
    _transcriptLabel.font = [NSFont systemFontOfSize:13.0 weight:NSFontWeightMedium];
    _transcriptLabel.textColor = [NSColor colorWithCalibratedWhite:0.96 alpha:0.95];
    _transcriptLabel.maximumNumberOfLines = 3;
    _transcriptLabel.placeholderString = @"按 ⌥Space 直接開口說話，或在下方輸入問題／指令…";
    _transcriptLabel.translatesAutoresizingMaskIntoConstraints = NO;

    NSView *transcriptBox = [[NSView alloc] init];
    transcriptBox.wantsLayer = YES;
    transcriptBox.layer.backgroundColor = [NSColor colorWithCalibratedWhite:1.0 alpha:0.06].CGColor;
    transcriptBox.layer.cornerRadius = 10.0;
    transcriptBox.translatesAutoresizingMaskIntoConstraints = NO;
    [transcriptBox addSubview:_transcriptLabel];
    [NSLayoutConstraint activateConstraints:@[
        [_transcriptLabel.topAnchor constraintEqualToAnchor:transcriptBox.topAnchor constant:8],
        [_transcriptLabel.bottomAnchor constraintEqualToAnchor:transcriptBox.bottomAnchor constant:-8],
        [_transcriptLabel.leadingAnchor constraintEqualToAnchor:transcriptBox.leadingAnchor constant:10],
        [_transcriptLabel.trailingAnchor constraintEqualToAnchor:transcriptBox.trailingAnchor constant:-10],
        [transcriptBox.heightAnchor constraintGreaterThanOrEqualToConstant:36]
    ]];

    NSScrollView *scroll = [[NSScrollView alloc] init];
    scroll.hasVerticalScroller = YES;
    scroll.drawsBackground = NO;
    scroll.borderType = NSNoBorder;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;

    _responseTextView = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 490, 140)];
    _responseTextView.editable = NO;
    _responseTextView.selectable = YES;
    _responseTextView.drawsBackground = NO;
    _responseTextView.textColor = [NSColor colorWithCalibratedWhite:0.94 alpha:1.0];
    _responseTextView.font = [NSFont systemFontOfSize:13.5 weight:NSFontWeightRegular];
    _responseTextView.textContainerInset = NSMakeSize(4, 6);
    _responseTextView.autoresizingMask = NSViewWidthSizable;
    scroll.documentView = _responseTextView;

    _inputField = [[NSTextField alloc] init];
    _inputField.placeholderString = @"也可打字按 Enter（支援「翻成德文」「看截圖」「存筆記」…）";
    _inputField.font = [NSFont systemFontOfSize:12.5];
    _inputField.focusRingType = NSFocusRingTypeNone;
    _inputField.bezelStyle = NSTextFieldRoundedBezel;
    _inputField.delegate = self;
    _inputField.translatesAutoresizingMaskIntoConstraints = NO;

    _micButton = [self makeButton:@" 說話 (⌥Space)" symbol:@"mic.fill" tint:_goldAccent action:@selector(handleMic)];
    _stopSpeakButton = [self makeButton:@" 靜音" symbol:@"speaker.slash.fill" tint:NSColor.systemOrangeColor action:@selector(handleStopSpeak)];
    _stopSpeakButton.hidden = YES;
    NSButton *copyBtn = [self makeButton:@" 複製" symbol:@"doc.on.doc" tint:NSColor.whiteColor action:@selector(handleCopy)];
    NSButton *obsBtn = [self makeButton:@" 存 Obsidian" symbol:@"tray.and.arrow.down" tint:NSColor.whiteColor action:@selector(handleSaveObsidian)];
    NSButton *clrBtn = [self makeButton:@" 清空" symbol:@"trash" tint:[NSColor colorWithCalibratedWhite:0.75 alpha:1.0] action:@selector(handleClear)];

    NSView *spacer2 = [[NSView alloc] init];
    NSStackView *toolbar = [NSStackView stackViewWithViews:@[_micButton, _stopSpeakButton, spacer2, copyBtn, obsBtn, clrBtn]];
    toolbar.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    toolbar.alignment = NSLayoutAttributeCenterY;
    toolbar.spacing = 6.0;
    toolbar.translatesAutoresizingMaskIntoConstraints = NO;

    NSStackView *root = [NSStackView stackViewWithViews:@[header, transcriptBox, scroll, _inputField, toolbar]];
    root.orientation = NSUserInterfaceLayoutOrientationVertical;
    root.alignment = NSLayoutAttributeLeading;
    root.spacing = 10.0;
    root.translatesAutoresizingMaskIntoConstraints = NO;
    [visual addSubview:root];

    [NSLayoutConstraint activateConstraints:@[
        [root.topAnchor constraintEqualToAnchor:visual.topAnchor constant:14],
        [root.bottomAnchor constraintEqualToAnchor:visual.bottomAnchor constant:-12],
        [root.leadingAnchor constraintEqualToAnchor:visual.leadingAnchor constant:16],
        [root.trailingAnchor constraintEqualToAnchor:visual.trailingAnchor constant:-16],
        [header.widthAnchor constraintEqualToAnchor:root.widthAnchor],
        [transcriptBox.widthAnchor constraintEqualToAnchor:root.widthAnchor],
        [scroll.widthAnchor constraintEqualToAnchor:root.widthAnchor],
        [scroll.heightAnchor constraintGreaterThanOrEqualToConstant:125],
        [_inputField.widthAnchor constraintEqualToAnchor:root.widthAnchor],
        [toolbar.widthAnchor constraintEqualToAnchor:root.widthAnchor]
    ]];
}

- (void)setStatus:(NSString *)text color:(NSColor *)color listening:(BOOL)listening {
    _statusLabel.stringValue = text;
    _statusDot.layer.backgroundColor = color.CGColor;
    _modeBadge.stringValue = [NSString stringWithFormat:@" %@ ", SrutiModeDisplayName(SrutiConfig.shared.mode)];
    _micButton.title = listening ? @" 停止 (⌥Space)" : @" 說話 (⌥Space)";
    _micButton.image = [NSImage imageWithSystemSymbolName:(listening ? @"stop.circle.fill" : @"mic.fill") accessibilityDescription:nil];
    _micButton.contentTintColor = listening ? NSColor.systemRedColor : _goldAccent;
}
- (void)setTranscript:(NSString *)text { _transcriptLabel.stringValue = text ?: @""; }
- (void)setResponse:(NSString *)text {
    _responseTextView.string = text ?: @"";
    [_responseTextView scrollToEndOfDocument:nil];
}
- (void)appendResponse:(NSString *)chunk {
    if (chunk.length == 0) return;
    _responseTextView.string = [_responseTextView.string stringByAppendingString:chunk];
    [_responseTextView scrollToEndOfDocument:nil];
}
- (void)setSpeaking:(BOOL)speaking { _stopSpeakButton.hidden = !speaking; }
- (NSString *)currentResponseText { return _responseTextView.string ?: @""; }

- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)commandSelector {
    (void)control; (void)textView;
    if (commandSelector == @selector(insertNewline:)) {
        NSString *txt = [_inputField.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (txt.length > 0) {
            _inputField.stringValue = @"";
            if (self.onSubmitText) self.onSubmitText(txt);
        }
        return YES;
    }
    if (commandSelector == @selector(cancelOperation:)) {
        if (self.onClose) self.onClose();
        return YES;
    }
    return NO;
}

- (void)handleMic { if (self.onMicToggle) self.onMicToggle(); }
- (void)handleStopSpeak { if (self.onStopSpeaking) self.onStopSpeaking(); }
- (void)handleCopy { if (self.onCopy) self.onCopy(); }
- (void)handleSaveObsidian { if (self.onSaveObsidian) self.onSaveObsidian(); }
- (void)handleClear { if (self.onClear) self.onClear(); }
- (void)handleClose { if (self.onClose) self.onClose(); }
@end

// MARK: - Application Delegate

@interface SrutiAppDelegate : NSObject <NSApplicationDelegate>
@end

@implementation SrutiAppDelegate {
    NSStatusItem *_statusItem;
    SrutiHotKeyManager *_hotKeys;
    SrutiSpeechController *_speech;
    SrutiOllamaClient *_ollama;
    SrutiSpeaker *_speaker;
    SrutiHUDPanel *_hud;
    NSMutableArray<NSDictionary *> *_history;
    BOOL _ollamaHealthy;
    NSNumber *_activeOneShotMode;
}

- (NSString *)systemPrompt {
    return @"你是 Śruti（श्रुति），運行在使用者本機 Mac 上的離線語音助手，由 Google Gemma 4 驅動。\n"
           @"原則：\n"
           @"1. 預設使用簡潔、自然、曉暢的現代繁體中文回覆（保留學術專有名詞，避免假古董文言腔）。\n"
           @"2. 回覆適合語音對話與快速閱讀：先講結論，條理清楚，不說無謂寒暄。\n"
           @"3. 絕不捏造文獻、頁碼或事實。";
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];

    _hotKeys = [[SrutiHotKeyManager alloc] init];
    _speech = [[SrutiSpeechController alloc] init];
    _ollama = [[SrutiOllamaClient alloc] init];
    _speaker = [[SrutiSpeaker alloc] init];
    _hud = [[SrutiHUDPanel alloc] init];
    _history = [NSMutableArray array];

    _statusItem = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    [self updateStatusIconListening:NO];
    [self rebuildMenu];
    [self wireCallbacks];
    [_hotKeys registerHotKeys];
    [self refreshOllamaHealth];
}

- (void)updateStatusIconListening:(BOOL)listening {
    NSStatusBarButton *btn = _statusItem.button;
    if (!btn) return;
    NSImage *img = [NSImage imageWithSystemSymbolName:(listening ? @"waveform.circle.fill" : @"waveform.circle") accessibilityDescription:@"Śruti"];
    img.template = !listening;
    btn.image = img;
    btn.title = listening ? @" 聆聽中" : @" Śruti";
    btn.contentTintColor = listening ? NSColor.systemRedColor : nil;
}

- (void)rebuildMenu {
    NSMenu *menu = [[NSMenu alloc] init];
    SrutiConfig *cfg = SrutiConfig.shared;

    NSMenuItem *hdr = [[NSMenuItem alloc] initWithTitle:@"Śruti (श्रुति) · 本機離線語音助手" action:nil keyEquivalent:@""];
    hdr.enabled = NO;
    [menu addItem:hdr];

    NSString *hTitle = _ollamaHealthy
        ? [NSString stringWithFormat:@"● 本機已連線：%@", cfg.modelName]
        : @"○ 未偵測到 Ollama（點此重新檢測）";
    NSMenuItem *health = [[NSMenuItem alloc] initWithTitle:hTitle action:@selector(menuRefreshHealth) keyEquivalent:@""];
    health.target = self;
    [menu addItem:health];
    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *listen = [[NSMenuItem alloc] initWithTitle:(_speech.isListening ? @"停止聆聽（⌥ Space）" : @"開始語音對話／指令（⌥ Space）")
                                                    action:@selector(menuToggleListen) keyEquivalent:@""];
    listen.target = self;
    [menu addItem:listen];

    NSMenuItem *dictate = [[NSMenuItem alloc] initWithTitle:@"Typeless 聽寫潤飾（⌥⇧ Space）"
                                                     action:@selector(menuTriggerDictate) keyEquivalent:@""];
    dictate.target = self;
    [menu addItem:dictate];

    NSMenuItem *hudItem = [[NSMenuItem alloc] initWithTitle:(_hud.isVisible ? @"隱藏浮動視窗（⌥⌘ Space）" : @"顯示浮動視窗（⌥⌘ Space）")
                                                     action:@selector(menuToggleHUD) keyEquivalent:@""];
    hudItem.target = self;
    [menu addItem:hudItem];
    [menu addItem:[NSMenuItem separatorItem]];

    // Mode submenu
    NSMenu *modeMenu = [[NSMenu alloc] init];
    for (NSNumber *mn in @[@(SrutiModeAssistant), @(SrutiModeDictate)]) {
        SrutiMode m = (SrutiMode)mn.integerValue;
        NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:SrutiModeDisplayName(m) action:@selector(menuSelectMode:) keyEquivalent:@""];
        it.target = self;
        it.tag = m;
        it.state = (cfg.mode == m) ? NSControlStateValueOn : NSControlStateValueOff;
        [modeMenu addItem:it];
    }
    NSMenuItem *modeParent = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"預設模式：%@", SrutiModeDisplayName(cfg.mode)] action:nil keyEquivalent:@""];
    modeParent.submenu = modeMenu;
    [menu addItem:modeParent];

    // Language submenu
    NSMenu *langMenu = [[NSMenu alloc] init];
    NSArray<NSArray<NSString *> *> *langs = @[
        @[@"zh-TW", @"繁體中文 (zh-TW)"],
        @[@"zh-CN", @"簡體中文 (zh-CN)"],
        @[@"de-DE", @"Deutsch (de-DE)"],
        @[@"en-US", @"English (en-US)"]
    ];
    for (NSArray<NSString *> *pair in langs) {
        NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:pair[1] action:@selector(menuSelectLocale:) keyEquivalent:@""];
        it.target = self;
        it.representedObject = pair[0];
        it.state = [cfg.localeIdentifier isEqualToString:pair[0]] ? NSControlStateValueOn : NSControlStateValueOff;
        [langMenu addItem:it];
    }
    NSMenuItem *langParent = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"辨識語言：%@", cfg.localeIdentifier] action:nil keyEquivalent:@""];
    langParent.submenu = langMenu;
    [menu addItem:langParent];

    NSMenuItem *speakItem = [[NSMenuItem alloc] initWithTitle:@"語音唸出對話回覆" action:@selector(menuToggleSpeak) keyEquivalent:@""];
    speakItem.target = self;
    speakItem.state = cfg.speakReplies ? NSControlStateValueOn : NSControlStateValueOff;
    [menu addItem:speakItem];

    NSMenuItem *pasteItem = [[NSMenuItem alloc] initWithTitle:@"聽寫完成自動貼上（⌘V）" action:@selector(menuToggleAutoPaste) keyEquivalent:@""];
    pasteItem.target = self;
    pasteItem.state = cfg.autoPaste ? NSControlStateValueOn : NSControlStateValueOff;
    [menu addItem:pasteItem];

    NSMenuItem *thinkItem = [[NSMenuItem alloc] initWithTitle:@"開啟 Gemma 4 深度思考（較慢）" action:@selector(menuToggleThink) keyEquivalent:@""];
    thinkItem.target = self;
    thinkItem.state = cfg.enableThinking ? NSControlStateValueOn : NSControlStateValueOff;
    [menu addItem:thinkItem];

    NSMenuItem *autoItem = [[NSMenuItem alloc] initWithTitle:@"開機自動啟動 Śruti" action:@selector(menuToggleAutostart) keyEquivalent:@""];
    autoItem.target = self;
    autoItem.state = [self isAutostartEnabled] ? NSControlStateValueOn : NSControlStateValueOff;
    [menu addItem:autoItem];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *quit = [[NSMenuItem alloc] initWithTitle:@"結束 Śruti" action:@selector(menuQuit) keyEquivalent:@"q"];
    quit.target = self;
    [menu addItem:quit];

    _statusItem.menu = menu;
}

- (void)wireCallbacks {
    __weak typeof(self) ws = self;
    _hotKeys.onTrigger = ^(UInt32 hkId) {
        __strong typeof(ws) s = ws;
        if (!s) return;
        if (hkId == 1) [s toggleListeningWithOverride:nil];
        else if (hkId == 2) [s toggleListeningWithOverride:@(SrutiModeDictate)];
        else if (hkId == 3) [s toggleHUD];
    };

    _speech.onPartial = ^(NSString *text) {
        __strong typeof(ws) s = ws;
        if (s) [s->_hud setTranscript:[NSString stringWithFormat:@"🎙 %@", text]];
    };
    _speech.onFinal = ^(NSString *text) {
        __strong typeof(ws) s = ws;
        if (!s) return;
        [s updateStatusIconListening:NO];
        [s rebuildMenu];
        if (text.length == 0) {
            [s->_hud setStatus:@"沒聽到聲音 · 按 ⌥Space 再試一次" color:NSColor.systemYellowColor listening:NO];
            return;
        }
        [s->_hud setTranscript:[NSString stringWithFormat:@"「%@」", text]];
        SrutiMode m = s->_activeOneShotMode ? (SrutiMode)s->_activeOneShotMode.integerValue : SrutiConfig.shared.mode;
        s->_activeOneShotMode = nil;
        [s handleUtterance:text mode:m];
    };
    _speech.onError = ^(NSString *msg) {
        __strong typeof(ws) s = ws;
        if (!s) return;
        [s updateStatusIconListening:NO];
        [s rebuildMenu];
        [s->_hud setStatus:msg color:NSColor.systemRedColor listening:NO];
        [s->_hud orderFrontRegardless];
    };

    _speaker.onStateChange = ^(BOOL speaking) {
        __strong typeof(ws) s = ws;
        if (s) [s->_hud setSpeaking:speaking];
    };

    _hud.onMicToggle = ^{ [ws toggleListeningWithOverride:nil]; };
    _hud.onSubmitText = ^(NSString *txt) {
        __strong typeof(ws) s = ws;
        if (!s) return;
        [s->_hud setTranscript:[NSString stringWithFormat:@"「%@」", txt]];
        [s handleUtterance:txt mode:SrutiConfig.shared.mode];
    };
    _hud.onStopSpeaking = ^{
        __strong typeof(ws) s = ws;
        if (s) [s->_speaker stop];
    };
    _hud.onCopy = ^{
        __strong typeof(ws) s = ws;
        if (!s) return;
        NSString *txt = [[s->_hud currentResponseText] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (txt.length > 0) {
            [s copyToPasteboard:txt];
            [s->_hud setStatus:@"已複製到剪貼簿" color:NSColor.systemGreenColor listening:NO];
        }
    };
    _hud.onSaveObsidian = ^{
        __strong typeof(ws) s = ws;
        if (!s) return;
        NSString *txt = [[s->_hud currentResponseText] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (txt.length > 0) [s saveNoteToObsidian:@"Śruti 語音筆記" body:txt];
    };
    _hud.onClear = ^{
        __strong typeof(ws) s = ws;
        if (!s) return;
        [s->_history removeAllObjects];
        [s->_hud setTranscript:@""];
        [s->_hud setResponse:@""];
        [s->_hud setStatus:@"對話已清空 · 按 ⌥Space 說話" color:NSColor.systemGreenColor listening:NO];
    };
    _hud.onClose = ^{
        __strong typeof(ws) s = ws;
        if (!s) return;
        [s->_speech cancel];
        [s->_speaker stop];
        [s updateStatusIconListening:NO];
        [s->_hud orderOut:nil];
        [s rebuildMenu];
    };
}

- (void)toggleListeningWithOverride:(NSNumber *)overrideMode {
    [_speaker stop];
    if (_speech.isListening) {
        [_speech stopAndFinish];
        return;
    }
    _activeOneShotMode = overrideMode;
    SrutiMode effective = overrideMode ? (SrutiMode)overrideMode.integerValue : SrutiConfig.shared.mode;
    [_hud orderFrontRegardless];
    [_hud setStatus:@"檢查麥克風與語音辨識權限…" color:NSColor.systemYellowColor listening:NO];

    __weak typeof(self) ws = self;
    [_speech requestPermissions:^(BOOL granted, NSString *errMsg) {
        __strong typeof(ws) s = ws;
        if (!s) return;
        if (!granted) {
            [s->_hud setStatus:(errMsg ?: @"缺少語音權限") color:NSColor.systemRedColor listening:NO];
            [s showAlert:@"Śruti 需要麥克風與語音辨識權限" message:(errMsg ?: @"請在系統設定中開啟權限。")];
            return;
        }
        [s updateStatusIconListening:YES];
        [s rebuildMenu];
        NSString *hint = (effective == SrutiModeDictate)
            ? @"正在聽寫（停頓 2 秒自動潤飾，或再按 ⌥Space）…"
            : @"正在聆聽（停頓 2 秒自動送出，或再按 ⌥Space）…";
        [s->_hud setStatus:hint color:NSColor.systemRedColor listening:YES];
        [s->_hud setTranscript:@"🎙 聆聽中…"];
        [s->_speech startListeningWithLocale:SrutiConfig.shared.localeIdentifier autoStopOnSilence:YES];
    }];
}

- (void)toggleHUD {
    if (_hud.isVisible) [_hud orderOut:nil];
    else [_hud orderFrontRegardless];
    [self rebuildMenu];
}

// MARK: Voice Intent Router

- (BOOL)string:(NSString *)str containsAny:(NSArray<NSString *> *)keywords {
    for (NSString *kw in keywords) {
        if ([str containsString:kw]) return YES;
    }
    return NO;
}

- (void)handleUtterance:(NSString *)rawText mode:(SrutiMode)mode {
    NSString *text = [rawText stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (text.length == 0) return;

    if (mode == SrutiModeDictate) {
        [self runSingleTaskWithStatus:@"Gemma 4 正在去口癖與學術潤飾…"
                               system:@"你是 Typeless 風格的本機語音潤飾引擎。請將使用者的口述語音轉寫整理成流暢、準確的書面語：去除口癖（那個、就是、然後、嗯、呃）、補齊正確標點與段落、保留專有名詞原意。只輸出成品正文，絕不加任何解釋或引號。"
                                 user:text images:nil autoPaste:YES speak:NO alwaysCopy:YES obsidianTitle:nil];
        return;
    }

    NSString *lower = text.lowercaseString;

    // 1. Open App by Voice
    if ([self string:lower containsAny:@[@"打開", @"開啟", @"打开", @"开启", @"open "]]) {
        NSString *opened = [self tryOpenMentionedApp:lower];
        if (opened) {
            [_hud setResponse:[NSString stringWithFormat:@"已為你打開 %@。", opened]];
            [_hud setStatus:[NSString stringWithFormat:@"已執行 · 打開 %@", opened] color:NSColor.systemGreenColor listening:NO];
            if (SrutiConfig.shared.speakReplies) [_speaker speak:[NSString stringWithFormat:@"已打開 %@", opened]];
            return;
        }
    }

    // 2. Clipboard Vision OCR / LaTeX
    if ([self string:lower containsAny:@[@"截圖", @"截图", @"圖片", @"图片", @"這張圖", @"这张图", @"看圖", @"看图"]]) {
        NSString *b64 = [self readClipboardImageBase64];
        if (b64) {
            BOOL wantsLatex = [self string:lower containsAny:@[@"latex", @"公式", @"lipitex"]];
            NSString *prompt = wantsLatex
                ? [NSString stringWithFormat:@"請精確辨識這張圖片中的文字、符號或公式，直接輸出乾淨的 LaTeX 程式碼。使用者要求：%@", text]
                : [NSString stringWithFormat:@"請精確辨識並回答使用者關於這張圖片的要求（若是文字或表格請整理為乾淨 Markdown）。使用者要求：%@", text];
            [self runSingleTaskWithStatus:@"Gemma 4 視覺引擎正在看剪貼簿截圖…"
                                   system:[self systemPrompt]
                                     user:prompt images:@[b64] autoPaste:NO speak:NO alwaysCopy:YES obsidianTitle:nil];
        } else {
            [_hud setResponse:@"剪貼簿目前沒有圖片。請先按 ⌃⌘⇧4 截圖到剪貼簿，再按 ⌥Space 跟我說「看截圖」或「截圖轉 LaTeX」。"];
            [_hud setStatus:@"剪貼簿無圖片" color:NSColor.systemOrangeColor listening:NO];
        }
        return;
    }

    BOOL mentionsClip = [self string:lower containsAny:@[@"剪貼簿", @"剪贴板", @"剪貼板", @"這段", @"这段"]];

    // 3. Clipboard Translation
    if ([self string:lower containsAny:@[@"翻譯", @"翻译", @"翻成", @"翻為", @"翻为"]] && mentionsClip) {
        NSString *clip = [self readClipboardString];
        if (clip.length > 0) {
            NSString *target = @"自然曉暢的現代繁體中文（保留專有名詞）";
            if ([self string:lower containsAny:@[@"德文", @"德語", @"德语"]]) target = @"精準流暢的學術德文（Deutsch）";
            else if ([self string:lower containsAny:@[@"英文", @"英語", @"英语"]]) target = @"自然道地的學術英文（English）";
            [self runSingleTaskWithStatus:@"Gemma 4 正在離線翻譯剪貼簿…"
                                   system:[NSString stringWithFormat:@"你是專業學術翻譯。請將以下文字翻譯為%@，只輸出譯文，不加多餘解釋。", target]
                                     user:clip images:nil autoPaste:YES speak:NO alwaysCopy:YES obsidianTitle:nil];
            return;
        }
    }

    // 4. Clipboard Academic Polish
    if ([self string:lower containsAny:@[@"潤飾", @"润色", @"改寫", @"改写", @"去口癖"]] && mentionsClip) {
        NSString *clip = [self readClipboardString];
        if (clip.length > 0) {
            [self runSingleTaskWithStatus:@"Gemma 4 正在潤飾剪貼簿內容…"
                                   system:@"你是人文學術編輯。請將以下文字潤飾為流暢、嚴謹的學術書面語（若為中文用現代繁體中文，保留專有名詞，不造古董文言腔），只輸出潤飾後正文。"
                                     user:clip images:nil autoPaste:YES speak:NO alwaysCopy:YES obsidianTitle:nil];
            return;
        }
    }

    // 5. BibTeX Conversion
    if ([self string:lower containsAny:@[@"bibtex", @"書目", @"书目", @"引文格式"]]) {
        NSString *src = [self readClipboardString];
        if (src.length == 0) src = text;
        [self runSingleTaskWithStatus:@"Gemma 4 正在轉換標準 BibTeX…"
                               system:@"你是 BibTeX 專家。請將輸入文字轉成標準 BibTeX（保留原語種與變音符號，不編造欄位），只輸出 ```bibtex ... ```。"
                                 user:src images:nil autoPaste:YES speak:NO alwaysCopy:YES obsidianTitle:nil];
        return;
    }

    // 6. Save Voice Note directly to Obsidian
    if ([self string:lower containsAny:@[@"記到 obsidian", @"存到 obsidian", @"存筆記", @"記筆記", @"寫筆記", @"存笔记", @"记笔记"]]) {
        NSDateFormatter *df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"yyyy-MM-dd";
        NSString *today = [df stringFromDate:[NSDate date]];
        [self runSingleTaskWithStatus:@"Gemma 4 正在整理並存入 Obsidian…"
                               system:[NSString stringWithFormat:@"請將使用者的語音筆記整理成一份簡潔的 Obsidian Markdown 筆記，開頭附 YAML frontmatter（date: %@, tags: [2-4個相關標籤]），並分段整理重點。", today]
                                 user:text images:nil autoPaste:NO speak:NO alwaysCopy:YES obsidianTitle:@"Śruti 語音筆記"];
        return;
    }

    // 7. General Multi-Turn Voice Chat
    [self runMultiTurnChat:text];
}

- (void)runSingleTaskWithStatus:(NSString *)status
                         system:(NSString *)system
                           user:(NSString *)user
                         images:(NSArray<NSString *> *)images
                      autoPaste:(BOOL)autoPaste
                          speak:(BOOL)speak
                     alwaysCopy:(BOOL)alwaysCopy
                  obsidianTitle:(NSString *)obsidianTitle {
    [_hud setStatus:status color:NSColor.systemOrangeColor listening:NO];
    [_hud setResponse:@""];
    NSMutableDictionary *userMsg = [@{@"role": @"user", @"content": user} mutableCopy];
    if (images.count > 0) userMsg[@"images"] = images;
    NSArray *msgs = @[@{@"role": @"system", @"content": system}, userMsg];

    __weak typeof(self) ws = self;
    [_ollama streamChatWithMessages:msgs model:SrutiConfig.shared.modelName think:SrutiConfig.shared.enableThinking
        onDelta:^(NSString *chunk) {
            __strong typeof(ws) s = ws;
            if (s) [s->_hud appendResponse:chunk];
        }
        onComplete:^(NSString *full, NSError *err) {
            __strong typeof(ws) s = ws;
            if (!s) return;
            if (err) {
                [s->_hud setStatus:[NSString stringWithFormat:@"失敗：%@", err.localizedDescription] color:NSColor.systemRedColor listening:NO];
                return;
            }
            if (obsidianTitle) [s saveNoteToObsidian:obsidianTitle body:full];
            if (autoPaste || alwaysCopy) [s copyToPasteboard:full];
            if (autoPaste && SrutiConfig.shared.autoPaste) {
                BOOL pasted = [s tryAutoPaste];
                [s->_hud setStatus:(pasted ? @"完成 · 已自動貼入目前視窗" : @"完成 · 已複製到剪貼簿（按 ⌘V 貼上）")
                             color:NSColor.systemGreenColor listening:NO];
            } else if (!obsidianTitle) {
                [s->_hud setStatus:(alwaysCopy ? @"完成 · 已複製到剪貼簿（按 ⌘V 貼上）" : @"完成 · 按 ⌥Space 繼續")
                             color:NSColor.systemGreenColor listening:NO];
            }
            if (speak && SrutiConfig.shared.speakReplies) [s->_speaker speak:full];
        }];
}

- (void)runMultiTurnChat:(NSString *)userText {
    [_hud setStatus:@"Gemma 4 正在回覆…" color:NSColor.systemOrangeColor listening:NO];
    [_hud setResponse:@""];
    if (_history.count == 0) {
        [_history addObject:@{@"role": @"system", @"content": [self systemPrompt]}];
    }
    [_history addObject:@{@"role": @"user", @"content": userText}];
    if (_history.count > 13) {
        NSArray *tail = [_history subarrayWithRange:NSMakeRange(_history.count - 12, 12)];
        NSDictionary *sys = _history[0];
        [_history removeAllObjects];
        [_history addObject:sys];
        [_history addObjectsFromArray:tail];
    }

    __weak typeof(self) ws = self;
    [_ollama streamChatWithMessages:_history model:SrutiConfig.shared.modelName think:SrutiConfig.shared.enableThinking
        onDelta:^(NSString *chunk) {
            __strong typeof(ws) s = ws;
            if (s) [s->_hud appendResponse:chunk];
        }
        onComplete:^(NSString *full, NSError *err) {
            __strong typeof(ws) s = ws;
            if (!s) return;
            if (err) {
                [s->_hud setStatus:[NSString stringWithFormat:@"連線失敗：%@", err.localizedDescription] color:NSColor.systemRedColor listening:NO];
                return;
            }
            [s->_history addObject:@{@"role": @"assistant", @"content": full}];
            [s copyToPasteboard:full];
            [s->_hud setStatus:@"完成 · 已複製 · 按 ⌥Space 繼續對話" color:NSColor.systemGreenColor listening:NO];
            if (SrutiConfig.shared.speakReplies) [s->_speaker speak:full];
        }];
}

// MARK: Helpers

- (NSString *)tryOpenMentionedApp:(NSString *)lower {
    NSString *home = NSFileManager.defaultManager.homeDirectoryForCurrentUser.path;
    NSArray<NSDictionary *> *apps = @[
        @{@"kw": @[@"vyutpatti", @"詞源", @"語源"], @"name": @"Vyutpatti", @"path": [home stringByAppendingPathComponent:@".gemini/antigravity/scratch/philologia-reader/Vyutpatti.app"]},
        @{@"kw": @[@"lipitex", @"latex", @"排版"], @"name": @"LipiTeX", @"path": [home stringByAppendingPathComponent:@".gemini/antigravity/scratch/LipiTeX/LipiTeX.app"]},
        @{@"kw": @[@"obsidian", @"筆記", @"笔记"], @"name": @"Obsidian", @"path": @"/Applications/Obsidian.app"},
        @{@"kw": @[@"prakriya", @"prakriyā", @"梵藏"], @"name": @"Prakriyā", @"path": [home stringByAppendingPathComponent:@"Applications/Chrome Apps.localized/Prakriyā · 梵藏語文學互動學習平台.app"]},
        @{@"kw": @[@"chrome", @"瀏覽器", @"浏览器"], @"name": @"Google Chrome", @"path": @"/Applications/Google Chrome.app"},
        @{@"kw": @[@"word"], @"name": @"Microsoft Word", @"path": @"/Applications/Microsoft Word.app"},
        @{@"kw": @[@"goldendict", @"辭典", @"詞典"], @"name": @"GoldenDict", @"path": @"/Applications/GoldenDict.app"},
        @{@"kw": @[@"notion"], @"name": @"Notion", @"path": @"/Applications/Notion.app"},
        @{@"kw": @[@"wechat", @"微信"], @"name": @"WeChat", @"path": @"/Applications/WeChat.app"}
    ];
    for (NSDictionary *a in apps) {
        if ([self string:lower containsAny:a[@"kw"]] && [NSFileManager.defaultManager fileExistsAtPath:a[@"path"]]) {
            [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:a[@"path"]]];
            return a[@"name"];
        }
    }
    return nil;
}

- (NSString *)readClipboardString {
    return [[NSPasteboard.generalPasteboard stringForType:NSPasteboardTypeString]
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (NSString *)readClipboardImageBase64 {
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    NSData *png = [pb dataForType:NSPasteboardTypePNG];
    if (png.length > 0) return [png base64EncodedStringWithOptions:0];
    NSData *tiff = [pb dataForType:NSPasteboardTypeTIFF];
    if (tiff.length > 0) {
        NSBitmapImageRep *rep = [NSBitmapImageRep imageRepWithData:tiff];
        NSData *converted = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        if (converted.length > 0) return [converted base64EncodedStringWithOptions:0];
    }
    return nil;
}

- (void)copyToPasteboard:(NSString *)text {
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard setString:text forType:NSPasteboardTypeString];
}

- (BOOL)tryAutoPaste {
    if (!AXIsProcessTrusted()) return NO;
    CGEventSourceRef src = CGEventSourceCreate(kCGEventSourceStateHIDSystemState);
    CGEventRef down = CGEventCreateKeyboardEvent(src, (CGKeyCode)kVK_ANSI_V, true);
    CGEventSetFlags(down, kCGEventFlagMaskCommand);
    CGEventRef up = CGEventCreateKeyboardEvent(src, (CGKeyCode)kVK_ANSI_V, false);
    CGEventSetFlags(up, kCGEventFlagMaskCommand);
    CGEventPost(kCGHIDEventTap, down);
    CGEventPost(kCGHIDEventTap, up);
    CFRelease(down);
    CFRelease(up);
    if (src) CFRelease(src);
    return YES;
}

- (void)saveNoteToObsidian:(NSString *)title body:(NSString *)body {
    NSURL *inbox = SrutiConfig.shared.obsidianInboxURL;
    NSError *err = nil;
    [NSFileManager.defaultManager createDirectoryAtURL:inbox withIntermediateDirectories:YES attributes:nil error:&err];
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyyMMdd-HHmmss";
    NSURL *file = [inbox URLByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@.md", title, [df stringFromDate:[NSDate date]]]];
    if ([body writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:&err]) {
        [_hud setStatus:[NSString stringWithFormat:@"已存入 Obsidian Inbox/%@", file.lastPathComponent] color:NSColor.systemGreenColor listening:NO];
    } else {
        [_hud setStatus:[NSString stringWithFormat:@"存檔失敗：%@", err.localizedDescription] color:NSColor.systemRedColor listening:NO];
    }
}

- (void)refreshOllamaHealth {
    __weak typeof(self) ws = self;
    [_ollama checkHealth:^(BOOL ok, NSArray<NSString *> *models) {
        __strong typeof(ws) s = ws;
        if (!s) return;
        s->_ollamaHealthy = ok;
        if (ok && models.count > 0 && ![models containsObject:SrutiConfig.shared.modelName]) {
            SrutiConfig.shared.modelName = models[0];
        }
        [s rebuildMenu];
    }];
}

- (void)showAlert:(NSString *)title message:(NSString *)msg {
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *a = [[NSAlert alloc] init];
    a.messageText = title;
    a.informativeText = msg;
    a.alertStyle = NSAlertStyleInformational;
    [a runModal];
}

- (NSURL *)launchAgentURL {
    return [NSFileManager.defaultManager.homeDirectoryForCurrentUser URLByAppendingPathComponent:@"Library/LaunchAgents/com.vyutpatti.sruti.plist"];
}
- (BOOL)isAutostartEnabled {
    return [NSFileManager.defaultManager fileExistsAtPath:self.launchAgentURL.path];
}
- (void)setAutostartEnabled:(BOOL)enabled {
    if (enabled) {
        NSString *exec = NSBundle.mainBundle.executablePath;
        if (exec.length == 0) return;
        NSDictionary *plist = @{
            @"Label": @"com.vyutpatti.sruti",
            @"ProgramArguments": @[exec],
            @"RunAtLoad": @YES,
            @"KeepAlive": @NO
        };
        NSData *data = [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListXMLFormat_v1_0 options:0 error:nil];
        [NSFileManager.defaultManager createDirectoryAtURL:self.launchAgentURL.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
        [data writeToURL:self.launchAgentURL atomically:YES];
    } else {
        [NSFileManager.defaultManager removeItemAtURL:self.launchAgentURL error:nil];
    }
}

// MARK: Menu Actions

- (void)menuRefreshHealth { [self refreshOllamaHealth]; }
- (void)menuToggleListen { [self toggleListeningWithOverride:nil]; }
- (void)menuTriggerDictate { [self toggleListeningWithOverride:@(SrutiModeDictate)]; }
- (void)menuToggleHUD { [self toggleHUD]; }
- (void)menuSelectMode:(NSMenuItem *)sender {
    SrutiConfig.shared.mode = (SrutiMode)sender.tag;
    [_hud setStatus:[NSString stringWithFormat:@"已切換：%@", SrutiModeDisplayName(SrutiConfig.shared.mode)] color:NSColor.systemGreenColor listening:NO];
    [self rebuildMenu];
}
- (void)menuSelectLocale:(NSMenuItem *)sender {
    if ([sender.representedObject isKindOfClass:[NSString class]]) {
        SrutiConfig.shared.localeIdentifier = sender.representedObject;
        [self rebuildMenu];
    }
}
- (void)menuToggleSpeak {
    SrutiConfig.shared.speakReplies = !SrutiConfig.shared.speakReplies;
    if (!SrutiConfig.shared.speakReplies) [_speaker stop];
    [self rebuildMenu];
}
- (void)menuToggleAutoPaste {
    SrutiConfig.shared.autoPaste = !SrutiConfig.shared.autoPaste;
    if (SrutiConfig.shared.autoPaste && !AXIsProcessTrusted()) {
        NSDictionary *opts = @{(__bridge id)kAXTrustedCheckOptionPrompt: @YES};
        AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)opts);
    }
    [self rebuildMenu];
}
- (void)menuToggleThink {
    SrutiConfig.shared.enableThinking = !SrutiConfig.shared.enableThinking;
    [self rebuildMenu];
}
- (void)menuToggleAutostart {
    [self setAutostartEnabled:![self isAutostartEnabled]];
    [self rebuildMenu];
}
- (void)menuQuit {
    [NSApp terminate:nil];
}
@end

int main(int argc, const char *argv[]) {
    (void)argc; (void)argv;
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        SrutiAppDelegate *delegate = [[SrutiAppDelegate alloc] init];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
