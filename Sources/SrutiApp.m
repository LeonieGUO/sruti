#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>
#import <QuartzCore/QuartzCore.h>
#import <Speech/Speech.h>
#import <math.h>

typedef NS_ENUM(NSInteger, SrutiMode) {
    SrutiModeAssistant = 0, // 智能對話・語音指令
    SrutiModeDictate   = 1, // Typeless 聽寫去口癖潤飾
    SrutiModeSpeakEdit = 2  // 選中文字語音改寫
};

static NSString *SrutiModeDisplayName(SrutiMode mode) {
    switch (mode) {
        case SrutiModeDictate:   return @"Typeless 聽寫";
        case SrutiModeSpeakEdit: return @"選字語音改寫";
        default:                 return @"智能對話・指令";
    }
}

static NSString *const kSrutiVoiceCloneSampleText =
    @"你好，這是我的個人語音音色樣本。今天天氣晴朗，我正在測試本機離線語音助手的自然發音與語調。";

// MARK: - Config

@interface SrutiConfig : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) NSString *ollamaBaseURL;
@property (nonatomic, readonly) NSString *voiceServerBaseURL;
@property (nonatomic, copy) NSString *modelName;
@property (nonatomic, assign) SrutiMode mode;
@property (nonatomic, copy) NSString *localeIdentifier;
@property (nonatomic, assign) BOOL speakReplies;
@property (nonatomic, assign) BOOL autoPaste;
@property (nonatomic, assign) BOOL restoreClipboard;
@property (nonatomic, assign) BOOL enableThinking;
@property (nonatomic, assign) NSTimeInterval silenceTimeout; // 0 = manual stop
@property (nonatomic, copy) NSString *voiceIdentifier;       // @"" = auto best
@property (nonatomic, copy) NSString *edgeVoiceName;         // Chinese: @"zh-CN-XiaoxiaoNeural"
@property (nonatomic, copy) NSString *edgeVoiceEn;           // British English: @"en-GB-SoniaNeural"
@property (nonatomic, copy) NSString *edgeVoiceDe;           // German: @"de-DE-SeraphinaMultilingualNeural"
@property (nonatomic, readonly) NSString *edgeTTSBinaryPath;
@property (nonatomic, assign) float speechRateMultiplier;    // 0.85 - 1.25
@property (nonatomic, assign) BOOL useLocalVoiceClone;
@property (nonatomic, assign) BOOL wakeWordEnabled;
@property (nonatomic, copy) NSString *wakeWordPhrase;
@property (nonatomic, assign) BOOL wakeGreetingEnabled;
@property (nonatomic, readonly) NSURL *obsidianInboxURL;
@property (nonatomic, readonly) NSURL *configDirURL;
@property (nonatomic, readonly) NSURL *dictionaryFileURL;
@property (nonatomic, readonly) NSURL *historyFileURL;
@property (nonatomic, readonly) NSURL *voiceCloneDirURL;
@property (nonatomic, readonly) NSURL *voiceCloneWavURL;
@property (nonatomic, readonly) NSURL *voiceCloneTextURL;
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
- (NSString *)voiceServerBaseURL {
    NSString *env = NSProcessInfo.processInfo.environment[@"SRUTI_VOICE_URL"];
    if (env.length > 0) {
        return [env stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
    }
    NSString *saved = [NSUserDefaults.standardUserDefaults stringForKey:@"sruti.voiceServerURL"];
    if (saved.length > 0) {
        return [saved stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
    }
    return @"http://127.0.0.1:11435";
}
- (NSString *)modelName {
    return [NSUserDefaults.standardUserDefaults stringForKey:@"sruti.model"] ?: @"gemma4:e2b-it-q4_K_M";
}
- (void)setModelName:(NSString *)modelName {
    [NSUserDefaults.standardUserDefaults setObject:modelName forKey:@"sruti.model"];
}
- (SrutiMode)mode {
    NSInteger m = [NSUserDefaults.standardUserDefaults integerForKey:@"sruti.mode"];
    return (m == SrutiModeDictate) ? SrutiModeDictate : SrutiModeAssistant;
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
- (BOOL)restoreClipboard {
    id v = [NSUserDefaults.standardUserDefaults objectForKey:@"sruti.restoreClipboard"];
    return v ? [v boolValue] : YES;
}
- (void)setRestoreClipboard:(BOOL)restoreClipboard {
    [NSUserDefaults.standardUserDefaults setBool:restoreClipboard forKey:@"sruti.restoreClipboard"];
}
- (BOOL)enableThinking {
    return [NSUserDefaults.standardUserDefaults boolForKey:@"sruti.enableThinking"];
}
- (void)setEnableThinking:(BOOL)enableThinking {
    [NSUserDefaults.standardUserDefaults setBool:enableThinking forKey:@"sruti.enableThinking"];
}
- (NSTimeInterval)silenceTimeout {
    id v = [NSUserDefaults.standardUserDefaults objectForKey:@"sruti.silenceTimeout"];
    return v ? [v doubleValue] : 2.2;
}
- (void)setSilenceTimeout:(NSTimeInterval)silenceTimeout {
    [NSUserDefaults.standardUserDefaults setDouble:silenceTimeout forKey:@"sruti.silenceTimeout"];
}
- (NSString *)voiceIdentifier {
    return [NSUserDefaults.standardUserDefaults stringForKey:@"sruti.voiceId"] ?: @"";
}
- (void)setVoiceIdentifier:(NSString *)voiceIdentifier {
    [NSUserDefaults.standardUserDefaults setObject:(voiceIdentifier ?: @"") forKey:@"sruti.voiceId"];
}
- (NSString *)edgeTTSBinaryPath {
    NSString *env = NSProcessInfo.processInfo.environment[@"SRUTI_EDGE_TTS_BIN"];
    if (env.length > 0 && [NSFileManager.defaultManager isExecutableFileAtPath:env]) return env;
    NSString *home = NSFileManager.defaultManager.homeDirectoryForCurrentUser.path;
    NSArray<NSString *> *candidates = @[
        [home stringByAppendingPathComponent:@".local/venvs/sruti-tts/bin/edge-tts"],
        @"/opt/homebrew/bin/edge-tts",
        @"/usr/local/bin/edge-tts"
    ];
    for (NSString *p in candidates) {
        if ([NSFileManager.defaultManager isExecutableFileAtPath:p]) return p;
    }
    return @"";
}
- (NSString *)edgeVoiceName {
    id v = [NSUserDefaults.standardUserDefaults objectForKey:@"sruti.edgeVoice"];
    if ([v isKindOfClass:[NSString class]]) return (NSString *)v;
    return self.edgeTTSBinaryPath.length > 0 ? @"zh-CN-XiaoxiaoNeural" : @"";
}
- (void)setEdgeVoiceName:(NSString *)edgeVoiceName {
    [NSUserDefaults.standardUserDefaults setObject:(edgeVoiceName ?: @"") forKey:@"sruti.edgeVoice"];
}
- (NSString *)edgeVoiceEn {
    NSString *v = [NSUserDefaults.standardUserDefaults stringForKey:@"sruti.edgeVoiceEn"];
    return v.length > 0 ? v : @"en-GB-SoniaNeural";
}
- (void)setEdgeVoiceEn:(NSString *)edgeVoiceEn {
    [NSUserDefaults.standardUserDefaults setObject:(edgeVoiceEn ?: @"en-GB-SoniaNeural") forKey:@"sruti.edgeVoiceEn"];
}
- (NSString *)edgeVoiceDe {
    NSString *v = [NSUserDefaults.standardUserDefaults stringForKey:@"sruti.edgeVoiceDe"];
    return v.length > 0 ? v : @"de-DE-SeraphinaMultilingualNeural";
}
- (void)setEdgeVoiceDe:(NSString *)edgeVoiceDe {
    [NSUserDefaults.standardUserDefaults setObject:(edgeVoiceDe ?: @"de-DE-SeraphinaMultilingualNeural") forKey:@"sruti.edgeVoiceDe"];
}
- (float)speechRateMultiplier {
    id v = [NSUserDefaults.standardUserDefaults objectForKey:@"sruti.speechRate"];
    float r = v ? [v floatValue] : 1.04f;
    return (r < 0.7f || r > 1.5f) ? 1.04f : r;
}
- (void)setSpeechRateMultiplier:(float)speechRateMultiplier {
    [NSUserDefaults.standardUserDefaults setFloat:speechRateMultiplier forKey:@"sruti.speechRate"];
}
- (BOOL)useLocalVoiceClone {
    return [NSUserDefaults.standardUserDefaults boolForKey:@"sruti.useLocalVoiceClone"];
}
- (void)setUseLocalVoiceClone:(BOOL)useLocalVoiceClone {
    [NSUserDefaults.standardUserDefaults setBool:useLocalVoiceClone forKey:@"sruti.useLocalVoiceClone"];
}
- (BOOL)wakeWordEnabled {
    return [NSUserDefaults.standardUserDefaults boolForKey:@"sruti.wakeWordEnabled"];
}
- (void)setWakeWordEnabled:(BOOL)wakeWordEnabled {
    [NSUserDefaults.standardUserDefaults setBool:wakeWordEnabled forKey:@"sruti.wakeWordEnabled"];
}
- (NSString *)wakeWordPhrase {
    NSString *v = [NSUserDefaults.standardUserDefaults stringForKey:@"sruti.wakeWordPhrase"];
    return v.length > 0 ? v : @"Hi Śruti";
}
- (void)setWakeWordPhrase:(NSString *)wakeWordPhrase {
    NSString *clean = [wakeWordPhrase stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    [NSUserDefaults.standardUserDefaults setObject:(clean.length > 0 ? clean : @"Hi Śruti") forKey:@"sruti.wakeWordPhrase"];
}
- (BOOL)wakeGreetingEnabled {
    id v = [NSUserDefaults.standardUserDefaults objectForKey:@"sruti.wakeGreetingEnabled"];
    return v ? [v boolValue] : YES;
}
- (void)setWakeGreetingEnabled:(BOOL)wakeGreetingEnabled {
    [NSUserDefaults.standardUserDefaults setBool:wakeGreetingEnabled forKey:@"sruti.wakeGreetingEnabled"];
}
- (NSURL *)configDirURL {
    return [NSFileManager.defaultManager.homeDirectoryForCurrentUser URLByAppendingPathComponent:@".config/sruti" isDirectory:YES];
}
- (NSURL *)dictionaryFileURL {
    return [self.configDirURL URLByAppendingPathComponent:@"dictionary.json"];
}
- (NSURL *)historyFileURL {
    return [self.configDirURL URLByAppendingPathComponent:@"history.json"];
}
- (NSURL *)voiceCloneDirURL {
    return [self.configDirURL URLByAppendingPathComponent:@"voice_clone" isDirectory:YES];
}
- (NSURL *)voiceCloneWavURL {
    return [self.voiceCloneDirURL URLByAppendingPathComponent:@"ref.wav"];
}
- (NSURL *)voiceCloneTextURL {
    return [self.voiceCloneDirURL URLByAppendingPathComponent:@"ref.txt"];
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

// MARK: - Personal Dictionary, Voice Snippets & Dictation History Store

@interface SrutiPersonalStore : NSObject
+ (instancetype)shared;
- (void)ensureDefaultDictionaryExists;
- (NSArray<NSString *> *)vocabularyTerms;
- (NSDictionary<NSString *, NSString *> *)replacements;
- (NSDictionary<NSString *, NSString *> *)snippets;
- (NSString *)matchSnippetForSpokenText:(NSString *)spokenText;
- (NSString *)applyReplacementsToText:(NSString *)text;
- (NSString *)vocabularyPromptInstruction;
- (NSArray<NSDictionary *> *)recentHistory;
- (void)recordHistoryText:(NSString *)text mode:(NSString *)modeName app:(NSString *)appName;
- (void)clearHistory;
@end

@implementation SrutiPersonalStore
+ (instancetype)shared {
    static SrutiPersonalStore *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        inst = [[SrutiPersonalStore alloc] init];
        [inst ensureDefaultDictionaryExists];
    });
    return inst;
}

- (void)ensureDefaultDictionaryExists {
    SrutiConfig *cfg = SrutiConfig.shared;
    [NSFileManager.defaultManager createDirectoryAtURL:cfg.configDirURL withIntermediateDirectories:YES attributes:nil error:nil];
    if (![NSFileManager.defaultManager fileExistsAtPath:cfg.dictionaryFileURL.path]) {
        NSDictionary *defaults = @{
            @"vocabulary": @[
                @"Śruti", @"Vyutpatti", @"Prakriyā", @"LipiTeX",
                @"Obsidian", @"BibTeX", @"LaTeX", @"Gemma 4",
                @"西夏文", @"梵文", @"古典藏文", @"語文學", @"般若波羅蜜"
            ],
            @"replacements": @{
                @"比布泰克斯": @"BibTeX",
                @"拉泰克": @"LaTeX",
                @"奧布西迪安": @"Obsidian"
            },
            @"snippets": @{
                @"插入讀書筆記模板": @"## 一句話總結\n\n## 核心論點\n- \n\n## 延伸問題\n- ",
                @"插入會議紀要模板": @"## 會議重點\n- \n\n## 待辦事項\n- [ ] "
            }
        };
        NSData *data = [NSJSONSerialization dataWithJSONObject:defaults options:NSJSONWritingPrettyPrinted error:nil];
        if (data) [data writeToURL:cfg.dictionaryFileURL atomically:YES];
    }
}

- (NSDictionary *)loadDictJSON {
    NSData *data = [NSData dataWithContentsOfURL:SrutiConfig.shared.dictionaryFileURL];
    if (!data) return @{};
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [obj isKindOfClass:[NSDictionary class]] ? obj : @{};
}

- (NSArray<NSString *> *)vocabularyTerms {
    id arr = [self loadDictJSON][@"vocabulary"];
    if (![arr isKindOfClass:[NSArray class]]) return @[];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (id item in (NSArray *)arr) {
        if ([item isKindOfClass:[NSString class]] && ((NSString *)item).length > 0) {
            [out addObject:item];
        }
    }
    return out;
}

- (NSDictionary<NSString *, NSString *> *)replacements {
    id d = [self loadDictJSON][@"replacements"];
    return [d isKindOfClass:[NSDictionary class]] ? d : @{};
}

- (NSDictionary<NSString *, NSString *> *)snippets {
    id d = [self loadDictJSON][@"snippets"];
    return [d isKindOfClass:[NSDictionary class]] ? d : @{};
}

- (NSString *)normalizedTrigger:(NSString *)raw {
    NSCharacterSet *strip = [NSCharacterSet characterSetWithCharactersInString:@" \t\n\r。，！？、.,!?:;「」『』\"'"];
    return [[raw stringByTrimmingCharactersInSet:strip] lowercaseString] ?: @"";
}

- (NSString *)matchSnippetForSpokenText:(NSString *)spokenText {
    NSString *norm = [self normalizedTrigger:spokenText];
    if (norm.length == 0) return nil;
    NSDictionary<NSString *, NSString *> *snips = [self snippets];
    for (NSString *k in snips) {
        if (![k isKindOfClass:[NSString class]]) continue;
        NSString *val = snips[k];
        if (![val isKindOfClass:[NSString class]]) continue;
        if ([norm isEqualToString:[self normalizedTrigger:k]]) {
            return val;
        }
    }
    return nil;
}

- (NSString *)applyReplacementsToText:(NSString *)text {
    if (text.length == 0) return text;
    NSString *result = text;
    NSDictionary<NSString *, NSString *> *reps = [self replacements];
    for (NSString *src in reps) {
        NSString *dst = reps[src];
        if ([src isKindOfClass:[NSString class]] && [dst isKindOfClass:[NSString class]] && src.length > 0) {
            result = [result stringByReplacingOccurrencesOfString:src withString:dst options:NSCaseInsensitiveSearch range:NSMakeRange(0, result.length)];
        }
    }
    return result;
}

- (NSString *)vocabularyPromptInstruction {
    NSArray<NSString *> *terms = [self vocabularyTerms];
    if (terms.count == 0) return @"";
    NSArray<NSString *> *capped = terms.count > 60 ? [terms subarrayWithRange:NSMakeRange(0, 60)] : terms;
    return [NSString stringWithFormat:@"\n個人詞典（若語音中出現諧音或相關詞，請優先使用以下正確拼寫）：%@", [capped componentsJoinedByString:@"、"]];
}

- (NSArray<NSDictionary *> *)recentHistory {
    NSData *data = [NSData dataWithContentsOfURL:SrutiConfig.shared.historyFileURL];
    if (!data) return @[];
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [obj isKindOfClass:[NSArray class]] ? obj : @[];
}

- (void)recordHistoryText:(NSString *)text mode:(NSString *)modeName app:(NSString *)appName {
    NSString *trimmed = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0) return;
    NSMutableArray<NSDictionary *> *items = [[self recentHistory] mutableCopy];
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"HH:mm";
    NSDictionary *entry = @{
        @"time": [df stringFromDate:[NSDate date]],
        @"mode": modeName ?: @"聽寫",
        @"app": appName ?: @"",
        @"text": trimmed
    };
    [items insertObject:entry atIndex:0];
    if (items.count > 15) {
        [items removeObjectsInRange:NSMakeRange(15, items.count - 15)];
    }
    [NSFileManager.defaultManager createDirectoryAtURL:SrutiConfig.shared.configDirURL withIntermediateDirectories:YES attributes:nil error:nil];
    NSData *data = [NSJSONSerialization dataWithJSONObject:items options:NSJSONWritingPrettyPrinted error:nil];
    if (data) [data writeToURL:SrutiConfig.shared.historyFileURL atomically:YES];
}

- (void)clearHistory {
    [NSFileManager.defaultManager removeItemAtURL:SrutiConfig.shared.historyFileURL error:nil];
}
@end

// MARK: - App Context, Selection Capture & Clipboard Preservation

@interface SrutiAppContext : NSObject
@property (nonatomic, copy) NSString *appName;
@property (nonatomic, copy) NSString *bundleId;
@property (nonatomic, copy) NSString *category;      // email | chat | code | academic | general
@property (nonatomic, copy) NSString *displayLabel;  // e.g. "Obsidian · 學術模式"
@property (nonatomic, copy) NSString *tonePrompt;
+ (instancetype)captureFrontmostExcludingSelf;
@end

@implementation SrutiAppContext
+ (instancetype)captureFrontmostExcludingSelf {
    NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (app && [app.bundleIdentifier isEqualToString:@"com.vyutpatti.sruti"]) {
        return nil;
    }
    SrutiAppContext *ctx = [[SrutiAppContext alloc] init];
    ctx.appName = app.localizedName ?: @"一般視窗";
    ctx.bundleId = (app.bundleIdentifier ?: @"").lowercaseString;
    NSString *lowName = ctx.appName.lowercaseString;

    BOOL isEmail = [ctx.bundleId containsString:@"mail"] || [ctx.bundleId containsString:@"outlook"] ||
                   [ctx.bundleId containsString:@"spark"] || [ctx.bundleId containsString:@"thunderbird"] ||
                   [lowName containsString:@"mail"];
    BOOL isChat = [ctx.bundleId containsString:@"wechat"] || [ctx.bundleId containsString:@"xinweave"] ||
                  [ctx.bundleId containsString:@"whatsapp"] || [ctx.bundleId containsString:@"mobilesms"] ||
                  [ctx.bundleId containsString:@"slack"] || [ctx.bundleId containsString:@"telegram"] ||
                  [ctx.bundleId containsString:@"discord"] || [ctx.bundleId containsString:@"line"] ||
                  [ctx.bundleId containsString:@"lark"] || [ctx.bundleId containsString:@"feishu"];
    BOOL isCode = [ctx.bundleId containsString:@"vscode"] || [ctx.bundleId containsString:@"cursor"] ||
                  [ctx.bundleId containsString:@"xcode"] || [ctx.bundleId containsString:@"terminal"] ||
                  [ctx.bundleId containsString:@"iterm"] || [ctx.bundleId containsString:@"warp"] ||
                  [ctx.bundleId containsString:@"jetbrains"] || [ctx.bundleId containsString:@"antigravity"];
    BOOL isAcademic = [ctx.bundleId containsString:@"obsidian"] || [ctx.bundleId containsString:@"word"] ||
                      [ctx.bundleId containsString:@"pages"] || [ctx.bundleId containsString:@"notion"] ||
                      [ctx.bundleId containsString:@"zotero"] || [ctx.bundleId containsString:@"tex"] ||
                      [lowName containsString:@"lipitex"] || [lowName containsString:@"vyutpatti"] ||
                      [lowName containsString:@"overleaf"] || [lowName containsString:@"scrivener"];

    if (isEmail) {
        ctx.category = @"email";
        ctx.displayLabel = [NSString stringWithFormat:@"%@ · 郵件", ctx.appName];
        ctx.tonePrompt = @"目前使用場景為「電子郵件」。請整理為禮貌、得體、分段清晰的郵件文字；若有問候語或結尾致意請自然換行排版。";
    } else if (isChat) {
        ctx.category = @"chat";
        ctx.displayLabel = [NSString stringWithFormat:@"%@ · 聊天", ctx.appName];
        ctx.tonePrompt = @"目前使用場景為「即時通訊聊天」。請保持自然親切、簡潔流暢的現代口語書面表達，不要過於官僚生硬，短句結尾不必強加過多嚴肅標點。";
    } else if (isCode) {
        ctx.category = @"code";
        ctx.displayLabel = [NSString stringWithFormat:@"%@ · 開發", ctx.appName];
        ctx.tonePrompt = @"目前使用場景為「程式開發／終端機」。請保持精煉精確的技術敘述，保留英文變數名、指令、檔名與反引號格式。";
    } else if (isAcademic) {
        ctx.category = @"academic";
        ctx.displayLabel = [NSString stringWithFormat:@"%@ · 學術", ctx.appName];
        ctx.tonePrompt = @"目前使用場景為「學術寫作／筆記」。請整理為曉暢明白、邏輯清晰的現代學術書面語（保留專有名詞與變音符號，絕不造古董文言腔）；若口述列舉多點（如第一、第二）請自動整理成條列清單。";
    } else {
        ctx.category = @"general";
        ctx.displayLabel = [NSString stringWithFormat:@"%@ · 通用", ctx.appName];
        ctx.tonePrompt = @"請整理為自然流暢、標點準確的現代書面語；若口述列舉多項要點，請自動排版為清晰條列。";
    }
    return ctx;
}
@end

static NSArray<NSDictionary<NSPasteboardType, NSData *> *> *SrutiSnapshotPasteboard(void) {
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    NSMutableArray *snapshot = [NSMutableArray array];
    for (NSPasteboardItem *item in pb.pasteboardItems) {
        NSMutableDictionary<NSPasteboardType, NSData *> *dict = [NSMutableDictionary dictionary];
        for (NSPasteboardType t in item.types) {
            NSData *d = [item dataForType:t];
            if (d) dict[t] = d;
        }
        if (dict.count > 0) [snapshot addObject:dict];
    }
    return snapshot;
}

static void SrutiRestorePasteboard(NSArray<NSDictionary<NSPasteboardType, NSData *> *> *snapshot, NSInteger expectedChangeCount) {
    if (snapshot.count == 0) return;
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    if (pb.changeCount != expectedChangeCount) return; // User copied something else in the meantime
    [pb clearContents];
    NSMutableArray<NSPasteboardItem *> *items = [NSMutableArray array];
    for (NSDictionary<NSPasteboardType, NSData *> *dict in snapshot) {
        NSPasteboardItem *item = [[NSPasteboardItem alloc] init];
        for (NSPasteboardType t in dict) {
            [item setData:dict[t] forType:t];
        }
        [items addObject:item];
    }
    [pb writeObjects:items];
}

static void SrutiPostCmdKey(CGKeyCode keyCode) {
    CGEventSourceRef src = CGEventSourceCreate(kCGEventSourceStateHIDSystemState);
    CGEventRef down = CGEventCreateKeyboardEvent(src, keyCode, true);
    CGEventSetFlags(down, kCGEventFlagMaskCommand);
    CGEventRef up = CGEventCreateKeyboardEvent(src, keyCode, false);
    CGEventSetFlags(up, kCGEventFlagMaskCommand);
    CGEventPost(kCGHIDEventTap, down);
    CGEventPost(kCGHIDEventTap, up);
    CFRelease(down);
    CFRelease(up);
    if (src) CFRelease(src);
}

static NSString *SrutiTryReadAXSelectedText(void) {
    if (!AXIsProcessTrusted()) return nil;
    AXUIElementRef sysWide = AXUIElementCreateSystemWide();
    AXUIElementRef focused = NULL;
    AXError err = AXUIElementCopyAttributeValue(sysWide, kAXFocusedUIElementAttribute, (CFTypeRef *)&focused);
    CFRelease(sysWide);
    if (err != kAXErrorSuccess || !focused) return nil;
    CFTypeRef selRef = NULL;
    err = AXUIElementCopyAttributeValue(focused, kAXSelectedTextAttribute, &selRef);
    CFRelease(focused);
    if (err == kAXErrorSuccess && selRef && CFGetTypeID(selRef) == CFStringGetTypeID()) {
        NSString *txt = [(__bridge_transfer NSString *)selRef stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        return txt.length > 0 ? txt : nil;
    }
    if (selRef) CFRelease(selRef);
    return nil;
}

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
    EventHotKeyRef _refs[4];
}
- (void)registerHotKeys {
    EventTypeSpec spec = { kEventClassKeyboard, kEventHotKeyPressed };
    InstallApplicationEventHandler(&SrutiHotKeyCallback, 1, &spec, (__bridge void *)self, &_handlerRef);
    OSType sig = 'SRUT';
    EventHotKeyID id1 = { sig, 1 }; // Option + Space (Voice Assistant / Default)
    EventHotKeyID id2 = { sig, 2 }; // Option + Shift + Space (Typeless Dictation)
    EventHotKeyID id3 = { sig, 3 }; // Option + Command + Space (Toggle HUD)
    EventHotKeyID id4 = { sig, 4 }; // Option + E (Speak-to-Edit Selected Text)
    RegisterEventHotKey(kVK_Space, optionKey, id1, GetApplicationEventTarget(), 0, &_refs[0]);
    RegisterEventHotKey(kVK_Space, optionKey | shiftKey, id2, GetApplicationEventTarget(), 0, &_refs[1]);
    RegisterEventHotKey(kVK_Space, optionKey | cmdKey, id3, GetApplicationEventTarget(), 0, &_refs[2]);
    RegisterEventHotKey(kVK_ANSI_E, optionKey, id4, GetApplicationEventTarget(), 0, &_refs[3]);
}
- (void)dealloc {
    for (int i = 0; i < 4; i++) {
        if (_refs[i]) UnregisterEventHotKey(_refs[i]);
    }
    if (_handlerRef) RemoveEventHandler(_handlerRef);
}
@end

// MARK: - Apple Speech Capture + Voice Clone Sample Recorder

@interface SrutiSpeechController : NSObject
@property (nonatomic, readonly) BOOL isListening;
@property (nonatomic, readonly) BOOL isRecordingSample;
@property (nonatomic, copy) void (^onPartial)(NSString *text);
@property (nonatomic, copy) void (^onFinal)(NSString *text);
@property (nonatomic, copy) void (^onError)(NSString *message);
@property (nonatomic, copy) void (^onAudioLevel)(float level);
- (void)requestPermissions:(void (^)(BOOL granted, NSString *errorMessage))completion;
- (void)startListeningWithLocale:(NSString *)localeId
               contextualStrings:(NSArray<NSString *> *)contextualStrings
                  silenceTimeout:(NSTimeInterval)silenceTimeout;
- (void)stopAndFinish;
- (void)cancel;
- (void)recordVoiceSampleToURL:(NSURL *)wavURL
                      duration:(NSTimeInterval)seconds
                    onProgress:(void (^)(NSTimeInterval remaining, float level))onProgress
                    completion:(void (^)(BOOL ok, NSString *errorMessage))completion;
@end

@implementation SrutiSpeechController {
    AVAudioEngine *_audioEngine;
    SFSpeechAudioBufferRecognitionRequest *_request;
    SFSpeechRecognitionTask *_task;
    SFSpeechRecognizer *_recognizer;
    NSTimer *_silenceTimer;
    NSTimer *_noSpeechTimer;
    NSString *_lastTranscript;
    float _peakAudioLevel;
    BOOL _hasReceivedSpeech;
    BOOL _isListening;

    AVAudioRecorder *_sampleRecorder;
    NSTimer *_sampleTimer;
    NSDate *_sampleEndDate;
    BOOL _isRecordingSample;
}
- (instancetype)init {
    self = [super init];
    if (self) {
        _lastTranscript = @"";
    }
    return self;
}
- (BOOL)isListening { return _isListening; }
- (BOOL)isRecordingSample { return _isRecordingSample; }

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

- (void)startListeningWithLocale:(NSString *)localeId
               contextualStrings:(NSArray<NSString *> *)contextualStrings
                  silenceTimeout:(NSTimeInterval)silenceTimeout {
    [self stopInternalEmitFinal:NO];
    _lastTranscript = @"";
    _hasReceivedSpeech = NO;
    _peakAudioLevel = 0.0f;

    NSLocale *locale = [NSLocale localeWithLocaleIdentifier:localeId];
    _recognizer = [[SFSpeechRecognizer alloc] initWithLocale:locale];
    if (!_recognizer || !_recognizer.isAvailable) {
        if (self.onError) self.onError([NSString stringWithFormat:@"無法啟動「%@」語音辨識，請確認系統聽寫已開啟。", localeId]);
        return;
    }

    _request = [[SFSpeechAudioBufferRecognitionRequest alloc] init];
    _request.shouldReportPartialResults = YES;
    if (contextualStrings.count > 0) {
        _request.contextualStrings = contextualStrings;
    }
    if (@available(macOS 13.0, *)) {
        _request.addsPunctuation = YES;
    }
    if (_recognizer.supportsOnDeviceRecognition) {
        _request.requiresOnDeviceRecognition = YES;
    }

    // Create a fresh AVAudioEngine per session so Bluetooth/USB input format changes are always respected
    _audioEngine = [[AVAudioEngine alloc] init];
    AVAudioInputNode *inputNode = _audioEngine.inputNode;
    AVAudioFormat *format = [inputNode inputFormatForBus:0];
    if (!format || format.sampleRate <= 0 || format.channelCount == 0) {
        format = [inputNode outputFormatForBus:0];
    }
    AVAudioFormat *tapFormat = (format && format.sampleRate > 0 && format.channelCount > 0) ? format : nil;
    [inputNode removeTapOnBus:0];
    __weak typeof(self) weakSelf = self;
    [inputNode installTapOnBus:0 bufferSize:1024 format:tapFormat block:^(AVAudioPCMBuffer *buffer, AVAudioTime *when) {
        (void)when;
        __strong typeof(weakSelf) s = weakSelf;
        if (!s || !s->_request) return;
        [s->_request appendAudioPCMBuffer:buffer];

        if (buffer.floatChannelData && buffer.frameLength > 0) {
            float *samples = buffer.floatChannelData[0];
            float sumSq = 0.0f;
            AVAudioFrameCount n = buffer.frameLength;
            for (AVAudioFrameCount i = 0; i < n; i++) {
                float v = samples[i];
                sumSq += v * v;
            }
            float rms = sqrtf(sumSq / (float)n);
            if (rms > s->_peakAudioLevel) s->_peakAudioLevel = rms;
            float norm = fminf(1.0f, fmaxf(0.0f, rms * 11.0f));
            dispatch_async(dispatch_get_main_queue(), ^{
                if (s.onAudioLevel && s->_isListening) s.onAudioLevel(norm);
            });
        }
    }];

    [_audioEngine prepare];
    NSError *err = nil;
    if (![_audioEngine startAndReturnError:&err]) {
        [self stopInternalEmitFinal:NO];
        if (self.onError) self.onError([NSString stringWithFormat:@"無法啟動麥克風：%@", err.localizedDescription]);
        return;
    }

    _isListening = YES;
    [[NSSound soundNamed:@"Tink"] play];

    // Safety watchdog: never stay stuck in "聆聽中" forever if mic is silent or Bluetooth hasn't connected
    _noSpeechTimer = [NSTimer scheduledTimerWithTimeInterval:10.0 repeats:NO block:^(NSTimer *t) {
        (void)t;
        __strong typeof(weakSelf) s = weakSelf;
        if (!s || !s->_isListening || s->_hasReceivedSpeech) return;
        float peak = s->_peakAudioLevel;
        [s stopInternalEmitFinal:NO];
        NSString *msg = (peak < 0.008f)
            ? @"麥克風沒有收到聲音（若使用 AirPods Max 請確認已戴上，或到系統設定切換輸入麥克風）"
            : @"有收到聲音但未辨識到語句 · 請確認系統聽寫已開啟，或再按 ⌥Space 重試";
        if (s.onError) s.onError(msg);
    }];

    _task = [_recognizer recognitionTaskWithRequest:_request resultHandler:^(SFSpeechRecognitionResult *result, NSError *error) {
        __strong typeof(weakSelf) s = weakSelf;
        if (!s || !s->_isListening) return;

        if (result) {
            NSString *txt = [result.bestTranscription.formattedString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (txt.length > 0) {
                s->_lastTranscript = txt;
                s->_hasReceivedSpeech = YES;
                dispatch_async(dispatch_get_main_queue(), ^{
                    [s->_noSpeechTimer invalidate];
                    s->_noSpeechTimer = nil;
                    if (s.onPartial) s.onPartial(txt);
                    if (silenceTimeout > 0.2) [s resetSilenceTimer:silenceTimeout];
                });
            }
            if (result.isFinal) {
                dispatch_async(dispatch_get_main_queue(), ^{ [s stopAndFinish]; });
            }
        }
        if (error) {
            if (error.code == 216) return; // Request intentionally cancelled
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!s->_isListening) return;
                if (s->_hasReceivedSpeech) {
                    [s stopAndFinish];
                } else {
                    float peak = s->_peakAudioLevel;
                    [s stopInternalEmitFinal:NO];
                    NSString *msg = (error.code == 1110)
                        ? (peak < 0.008f
                           ? @"未收到麥克風聲音（若使用 AirPods Max 請確認已戴上，或檢查系統聲音輸入裝置）"
                           : @"未偵測到清晰語音 · 請再按 ⌥Space 重試")
                        : [NSString stringWithFormat:@"語音辨識中斷：%@", error.localizedDescription];
                    if (s.onError) s.onError(msg);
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
    if (_isRecordingSample) {
        [_sampleTimer invalidate];
        _sampleTimer = nil;
        [_sampleRecorder stop];
        _sampleRecorder = nil;
        _isRecordingSample = NO;
    }
}

- (void)stopInternalEmitFinal:(BOOL)emit {
    [_silenceTimer invalidate];
    _silenceTimer = nil;
    [_noSpeechTimer invalidate];
    _noSpeechTimer = nil;
    NSString *captured = [_lastTranscript stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    BOOL wasListening = _isListening;
    _isListening = NO;

    if (_audioEngine) {
        if (_audioEngine.isRunning) {
            [_audioEngine stop];
        }
        [_audioEngine.inputNode removeTapOnBus:0];
        [_audioEngine reset];
        _audioEngine = nil; // Release Bluetooth HFP mic profile immediately
    }
    [_request endAudio];
    _request = nil;
    [_task cancel];
    _task = nil;
    if (self.onAudioLevel) self.onAudioLevel(0.0f);

    if (wasListening && emit) {
        [[NSSound soundNamed:@"Pop"] play];
        if (self.onFinal) self.onFinal(captured);
    }
}

- (void)recordVoiceSampleToURL:(NSURL *)wavURL
                      duration:(NSTimeInterval)seconds
                    onProgress:(void (^)(NSTimeInterval, float))onProgress
                    completion:(void (^)(BOOL, NSString *))completion {
    [self cancel];
    [NSFileManager.defaultManager createDirectoryAtURL:wavURL.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];

    NSDictionary *settings = @{
        AVFormatIDKey: @(kAudioFormatLinearPCM),
        AVSampleRateKey: @24000.0,
        AVNumberOfChannelsKey: @1,
        AVLinearPCMBitDepthKey: @16,
        AVLinearPCMIsFloatKey: @NO,
        AVLinearPCMIsBigEndianKey: @NO
    };
    NSError *err = nil;
    _sampleRecorder = [[AVAudioRecorder alloc] initWithURL:wavURL settings:settings error:&err];
    if (!_sampleRecorder || err) {
        if (completion) completion(NO, err.localizedDescription ?: @"無法初始化錄音器");
        return;
    }
    _sampleRecorder.meteringEnabled = YES;
    if (![_sampleRecorder record]) {
        if (completion) completion(NO, @"無法開始錄音，請檢查麥克風權限。");
        return;
    }
    _isRecordingSample = YES;
    _sampleEndDate = [NSDate dateWithTimeIntervalSinceNow:seconds];
    [[NSSound soundNamed:@"Tink"] play];

    __weak typeof(self) weakSelf = self;
    _sampleTimer = [NSTimer scheduledTimerWithTimeInterval:0.08 repeats:YES block:^(NSTimer *t) {
        __strong typeof(weakSelf) s = weakSelf;
        if (!s || !s->_isRecordingSample) { [t invalidate]; return; }
        [s->_sampleRecorder updateMeters];
        float db = [s->_sampleRecorder averagePowerForChannel:0]; // -160 .. 0
        float norm = fminf(1.0f, fmaxf(0.0f, (db + 50.0f) / 45.0f));
        NSTimeInterval rem = [s->_sampleEndDate timeIntervalSinceNow];
        if (rem <= 0) {
            [t invalidate];
            s->_sampleTimer = nil;
            [s->_sampleRecorder stop];
            s->_sampleRecorder = nil;
            s->_isRecordingSample = NO;
            [[NSSound soundNamed:@"Pop"] play];
            if (onProgress) onProgress(0, 0);
            if (completion) completion(YES, nil);
        } else {
            if (onProgress) onProgress(rem, norm);
        }
    }];
}
@end

// MARK: - On-Device "Hi Śruti" Hands-Free Wake Word Controller

@interface SrutiWakeWordController : NSObject
@property (nonatomic, readonly) BOOL isRunning;
@property (nonatomic, copy) NSString *wakePhrase;
@property (nonatomic, copy) NSString *localeIdentifier;
@property (nonatomic, copy) void (^onWakeDetected)(NSString *trailingCommand);
@property (nonatomic, copy) void (^onError)(NSString *message);
- (void)start;
- (void)stop;
@end

@implementation SrutiWakeWordController {
    AVAudioEngine *_audioEngine;
    SFSpeechRecognizer *_recognizer;
    SFSpeechAudioBufferRecognitionRequest *_request;
    SFSpeechRecognitionTask *_task;
    NSTimer *_rotateTimer;
    NSTimer *_handoffTimer;
    NSUInteger _generation;
    BOOL _isRunning;
    BOOL _wakeArmed;
    NSString *_pendingTrailing;
    NSDate *_lastTriggerDate;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _wakePhrase = @"Hi Śruti";
        _localeIdentifier = @"zh-TW";
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(handleAudioConfigChange:)
                                                   name:AVAudioEngineConfigurationChangeNotification
                                                 object:nil];
        [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self
                                                           selector:@selector(handleSystemWake:)
                                                               name:NSWorkspaceDidWakeNotification
                                                             object:nil];
    }
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:self];
    [self stop];
}

- (BOOL)isRunning { return _isRunning; }

- (void)handleAudioConfigChange:(NSNotification *)note {
    if (!_isRunning || note.object != _audioEngine) return;
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(450 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
        __strong typeof(ws) s = ws;
        if (!s || !s->_isRunning) return;
        [s stop];
        [s start];
    });
}

- (void)handleSystemWake:(NSNotification *)note {
    (void)note;
    if (!_isRunning) return;
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1200 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
        __strong typeof(ws) s = ws;
        if (!s || !s->_isRunning) return;
        [s stop];
        [s start];
    });
}

- (NSString *)normalizeForWake:(NSString *)raw {
    if (raw.length == 0) return @"";
    NSMutableString *m = [raw mutableCopy];
    CFStringTransform((__bridge CFMutableStringRef)m, NULL, kCFStringTransformStripDiacritics, false);
    NSString *low = [m lowercaseString];
    NSCharacterSet *strip = [NSCharacterSet characterSetWithCharactersInString:@",.!?;:'\"，。！？、；：「」『』（）()-—…\n\r\t"];
    NSArray<NSString *> *parts = [low componentsSeparatedByCharactersInSet:strip];
    NSString *joined = [parts componentsJoinedByString:@" "];
    NSRegularExpression *wsRe = [NSRegularExpression regularExpressionWithPattern:@"\\s+" options:0 error:nil];
    return [[wsRe stringByReplacingMatchesInString:joined options:0 range:NSMakeRange(0, joined.length) withTemplate:@" "]
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
}

- (BOOL)matchWakeInTranscript:(NSString *)rawTranscript trailingOut:(NSString **)outTrailing {
    if (rawTranscript.length == 0) return NO;
    NSString *norm = [self normalizeForWake:rawTranscript];
    if (norm.length == 0) return NO;
    NSString *compact = [norm stringByReplacingOccurrencesOfString:@" " withString:@""];

    // 1. Check exact normalized user wake phrase first (supports arbitrary custom wake words!)
    NSString *customNorm = [self normalizeForWake:self.wakePhrase];
    NSString *customCompact = [customNorm stringByReplacingOccurrencesOfString:@" " withString:@""];
    if (customCompact.length >= 2) {
        NSRange r = [norm rangeOfString:customNorm options:NSBackwardsSearch];
        if (r.location != NSNotFound) {
            if (outTrailing) {
                NSString *tail = [norm substringFromIndex:NSMaxRange(r)];
                *outTrailing = [tail stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            }
            return YES;
        }
        NSRange rc = [compact rangeOfString:customCompact options:NSBackwardsSearch];
        if (rc.location != NSNotFound) {
            if (outTrailing) {
                *outTrailing = [compact substringFromIndex:NSMaxRange(rc)];
            }
            return YES;
        }
    }

    // 2. If configured phrase targets Śruti / Sruti, also match common on-device ASR phonetic spellings
    BOOL isSrutiFamily = (customCompact.length == 0) ||
                         [customCompact containsString:@"sruti"] ||
                         [customCompact containsString:@"shruti"] ||
                         [customCompact containsString:@"舒提"] ||
                         [customCompact containsString:@"蘇提"];
    if (!isSrutiFamily) return NO;

    static NSRegularExpression *srutiRe = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *prefixes = @"(?:hi|hey|ok|okay|hello|hallo|halo|high|嗨|嘿|海|哈囉|哈嘍|你好|您好)";
        NSString *cores = @"(?:sruti|shruti|shruthi|sruthi|shrooti|sruty|shruty|schruti|schroti|"
                          @"ruti|rudy|trudi|trudy|fruity|shooty|snooty|rooty|suti|shuti|surety|sri\\s*ti|"
                          @"舒提|蘇提|書提|樹提|斯魯提|施魯提|師魯提|舒婷|淑婷|蘇婷|思提|如提|許提|緒提|疏提|殊提|雪提|路提|魯提|斯提|術提)";
        NSString *pat = [NSString stringWithFormat:@"%@\\s*%@", prefixes, cores];
        srutiRe = [NSRegularExpression regularExpressionWithPattern:pat options:NSRegularExpressionCaseInsensitive error:nil];
    });
    NSArray<NSTextCheckingResult *> *matches = [srutiRe matchesInString:norm options:0 range:NSMakeRange(0, norm.length)];
    if (matches.count == 0) return NO;
    NSTextCheckingResult *last = matches.lastObject;
    if (outTrailing) {
        NSString *tail = [norm substringFromIndex:NSMaxRange(last.range)];
        *outTrailing = [tail stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    }
    return YES;
}

- (void)start {
    if (_isRunning) return;
    if (SFSpeechRecognizer.authorizationStatus != SFSpeechRecognizerAuthorizationStatusAuthorized) return;
    if ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] != AVAuthorizationStatusAuthorized) return;

    NSLocale *locale = [NSLocale localeWithLocaleIdentifier:(self.localeIdentifier ?: @"zh-TW")];
    _recognizer = [[SFSpeechRecognizer alloc] initWithLocale:locale];
    if (!_recognizer || !_recognizer.isAvailable) {
        if (self.onError) self.onError(@"待命喚醒無法啟動：系統語音辨識目前不可用");
        return;
    }

    _audioEngine = [[AVAudioEngine alloc] init];
    AVAudioInputNode *inputNode = _audioEngine.inputNode;
    AVAudioFormat *format = [inputNode inputFormatForBus:0];
    if (!format || format.sampleRate <= 0 || format.channelCount == 0) {
        format = [inputNode outputFormatForBus:0];
    }
    AVAudioFormat *tapFormat = (format && format.sampleRate > 0 && format.channelCount > 0) ? format : nil;
    [inputNode removeTapOnBus:0];

    __weak typeof(self) ws = self;
    [inputNode installTapOnBus:0 bufferSize:2048 format:tapFormat block:^(AVAudioPCMBuffer *buffer, AVAudioTime *when) {
        (void)when;
        __strong typeof(ws) s = ws;
        if (!s) return;
        SFSpeechAudioBufferRecognitionRequest *req = nil;
        @synchronized(s) {
            req = s->_request;
        }
        if (req) [req appendAudioPCMBuffer:buffer];
    }];

    [_audioEngine prepare];
    NSError *err = nil;
    if (![_audioEngine startAndReturnError:&err]) {
        [self stop];
        if (self.onError) self.onError([NSString stringWithFormat:@"待命喚醒啟動失敗：%@", err.localizedDescription]);
        return;
    }

    _isRunning = YES;
    _wakeArmed = NO;
    _pendingTrailing = @"";
    [self beginRecognitionCycle];
}

- (void)beginRecognitionCycle {
    if (!_isRunning || !_recognizer) return;
    [_rotateTimer invalidate];
    _rotateTimer = nil;
    [_handoffTimer invalidate];
    _handoffTimer = nil;
    _wakeArmed = NO;
    _pendingTrailing = @"";
    _generation++;
    NSUInteger gen = _generation;

    @synchronized(self) {
        [_request endAudio];
        _request = nil;
    }
    [_task cancel];
    _task = nil;

    SFSpeechAudioBufferRecognitionRequest *req = [[SFSpeechAudioBufferRecognitionRequest alloc] init];
    req.shouldReportPartialResults = YES;
    NSMutableArray<NSString *> *hints = [@[
        @"Hi Śruti", @"Hey Śruti", @"Hi Sruti", @"Hey Sruti",
        @"Śruti", @"Sruti", @"Shruti", @"嗨 Śruti", @"嘿 Śruti", @"嗨舒提", @"嘿舒提"
    ] mutableCopy];
    if (self.wakePhrase.length > 0) [hints insertObject:self.wakePhrase atIndex:0];
    req.contextualStrings = hints;
    if (_recognizer.supportsOnDeviceRecognition) {
        req.requiresOnDeviceRecognition = YES;
    }

    @synchronized(self) {
        _request = req;
    }

    __weak typeof(self) ws = self;
    _task = [_recognizer recognitionTaskWithRequest:req resultHandler:^(SFSpeechRecognitionResult *result, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(ws) s = ws;
            if (!s || !s->_isRunning || gen != s->_generation) return;

            if (result) {
                NSString *txt = result.bestTranscription.formattedString ?: @"";
                NSString *trailing = nil;
                if ([s matchWakeInTranscript:txt trailingOut:&trailing]) {
                    if (s->_lastTriggerDate && [[NSDate date] timeIntervalSinceDate:s->_lastTriggerDate] < 2.8) {
                        return;
                    }
                    s->_wakeArmed = YES;
                    s->_pendingTrailing = trailing ?: @"";
                    // Wait briefly (0.55s if bare wake word, 1.4s if user continues speaking a command in one breath)
                    NSTimeInterval waitSec = (s->_pendingTrailing.length >= 2) ? 1.40 : 0.55;
                    [s->_handoffTimer invalidate];
                    s->_handoffTimer = [NSTimer scheduledTimerWithTimeInterval:waitSec repeats:NO block:^(NSTimer *t) {
                        (void)t;
                        [ws fireWakeHandoffForGeneration:gen];
                    }];
                    if (result.isFinal) {
                        [s fireWakeHandoffForGeneration:gen];
                    }
                    return;
                }
                if (result.isFinal) {
                    [s beginRecognitionCycle];
                }
            }
            if (error) {
                if (error.code == 216) return; // Cancelled intentionally
                if (s->_wakeArmed) {
                    [s fireWakeHandoffForGeneration:gen];
                    return;
                }
                // Quietly recycle on silence timeout (code 1110) or transient end-of-speech
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(350 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                    __strong typeof(ws) st = ws;
                    if (st && st->_isRunning && gen == st->_generation) {
                        [st beginRecognitionCycle];
                    }
                });
            }
        });
    }];

    // Proactively rotate before Apple Speech's ~60s task cap while keeping AVAudioEngine running smoothly
    _rotateTimer = [NSTimer scheduledTimerWithTimeInterval:45.0 repeats:NO block:^(NSTimer *t) {
        (void)t;
        __strong typeof(ws) s = ws;
        if (s && s->_isRunning && !s->_wakeArmed && gen == s->_generation) {
            [s beginRecognitionCycle];
        }
    }];
}

- (void)fireWakeHandoffForGeneration:(NSUInteger)gen {
    if (!_isRunning || !_wakeArmed || gen != _generation) return;
    NSString *cmd = [_pendingTrailing copy] ?: @"";
    _wakeArmed = NO;
    _pendingTrailing = @"";
    _lastTriggerDate = [NSDate date];
    // Tear down wake engine cleanly BEFORE handing microphone over to active listening
    [self stop];
    if (self.onWakeDetected) {
        self.onWakeDetected(cmd);
    }
}

- (void)stop {
    _generation++;
    _isRunning = NO;
    _wakeArmed = NO;
    _pendingTrailing = @"";
    [_rotateTimer invalidate];
    _rotateTimer = nil;
    [_handoffTimer invalidate];
    _handoffTimer = nil;

    @synchronized(self) {
        [_request endAudio];
        _request = nil;
    }
    [_task cancel];
    _task = nil;

    if (_audioEngine) {
        if (_audioEngine.isRunning) [_audioEngine stop];
        [_audioEngine.inputNode removeTapOnBus:0];
        [_audioEngine reset];
        _audioEngine = nil;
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
        @"keep_alive": @"5m", // free Gemma 4 memory after 5 idle minutes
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

// MARK: - Multi-Backend Voice Speaker (macOS Enhanced/Personal Voice + Local MLX Voice Clone)

@interface SrutiSpeaker : NSObject <AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate, NSURLSessionDataDelegate>
@property (nonatomic, copy) void (^onStateChange)(BOOL speaking);
@property (nonatomic, copy) void (^onNotice)(NSString *notice);
+ (NSArray<AVSpeechSynthesisVoice *> *)curatedVoices;
+ (BOOL)isPersonalVoice:(AVSpeechSynthesisVoice *)voice;
+ (NSString *)qualityBadgeForVoice:(AVSpeechSynthesisVoice *)voice;
+ (NSString *)testPhraseForCurrentVoice;
- (void)checkLocalVoiceServerHealth:(void (^)(BOOL ok, NSString *engineName))completion;
- (void)speak:(NSString *)text;
- (void)beginUtterance;
- (void)feedText:(NSString *)delta;
- (void)endUtterance;
- (void)prewarmWakeGreeting;
- (void)playWakeGreetingWithCompletion:(nullable void (^)(void))completion;
- (void)stop;
@end

@implementation SrutiSpeaker {
    AVSpeechSynthesizer *_synth;
    AVAudioPlayer *_player;
    AVAudioPlayer *_greetingPlayer;
    void (^_greetingCompletion)(void);
    AVSpeechUtterance *_greetingUtterance;
    NSURLSessionDataTask *_ttsTask;
    // Streaming clone playback (PCM16 mono 24 kHz -> AVAudioPlayerNode)
    NSURLSession *_streamSession;
    NSURLSessionDataTask *_streamTask;
    AVAudioEngine *_streamEngine;
    AVAudioPlayerNode *_streamNode;
    AVAudioFormat *_streamFormat;
    NSMutableData *_pcmCarry;
    NSUInteger _streamGeneration;
    NSInteger _pendingBuffers;
    BOOL _requestInFlight;
    BOOL _requestGotAudio;
    NSString *_currentRequestText;
    // Sentence pipeline
    NSMutableString *_textBuffer;
    NSMutableArray<NSString *> *_sentenceQueue;
    NSMutableSet<AVSpeechUtterance *> *_liveUtterances;
    // Edge neural TTS (zero-daemon, zero idle RAM, ordered parallel MP3 prefetch for ZH/EN/DE)
    NSMutableArray<NSMutableDictionary *> *_edgeSlots;
    NSMutableArray<NSTask *> *_edgeActiveTasks;
    BOOL _useEdge;
    NSUInteger _cloneRequestsStarted;
    BOOL _utteranceOpen;
    BOOL _useClone;
    BOOL _spokeFirst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _synth = [[AVSpeechSynthesizer alloc] init];
        _synth.delegate = self;
    }
    return self;
}

+ (BOOL)isPersonalVoice:(AVSpeechSynthesisVoice *)voice {
    if (@available(macOS 14.0, *)) {
        return (voice.voiceTraits & AVSpeechSynthesisVoiceTraitIsPersonalVoice) != 0;
    }
    return NO;
}

+ (NSString *)qualityBadgeForVoice:(AVSpeechSynthesisVoice *)voice {
    if ([self isPersonalVoice:voice]) return @"個人聲音";
    if (voice.quality == AVSpeechSynthesisVoiceQualityPremium) return @"高階神經";
    if (voice.quality == AVSpeechSynthesisVoiceQualityEnhanced) return @"增強音質";
    return @"";
}

+ (NSString *)testPhraseForCurrentVoice {
    SrutiConfig *cfg = SrutiConfig.shared;
    if (!cfg.useLocalVoiceClone && cfg.edgeVoiceName.length > 0 && cfg.edgeTTSBinaryPath.length > 0) {
        return @"你好，我是曉曉，現在由我為你清晰明快地朗讀回覆。";
    }
    if (!cfg.useLocalVoiceClone && cfg.voiceIdentifier.length > 0) {
        AVSpeechSynthesisVoice *v = [AVSpeechSynthesisVoice voiceWithIdentifier:cfg.voiceIdentifier];
        if (v) {
            if ([v.language hasPrefix:@"en"]) return @"Hello, this is your selected voice in Sruti, ready for offline assistance.";
            if ([v.language hasPrefix:@"de"]) return @"Hallo, dies ist deine gewählte Stimme in Sruti.";
        }
    }
    return @"你好，這是 Śruti 目前選用的語音音色。";
}

+ (NSArray<AVSpeechSynthesisVoice *> *)curatedVoices {
    NSArray<NSString *> *wantedLangs = @[@"zh-TW", @"zh-CN", @"zh-HK", @"en-US", @"de-DE"];
    NSMutableArray<AVSpeechSynthesisVoice *> *list = [NSMutableArray array];
    for (AVSpeechSynthesisVoice *v in [AVSpeechSynthesisVoice speechVoices]) {
        BOOL personal = [self isPersonalVoice:v];
        if (!personal && ![wantedLangs containsObject:v.language]) continue;
        // Skip novelty macOS sound-effect voices
        if (!personal && v.quality == AVSpeechSynthesisVoiceQualityDefault) {
            NSString *n = v.name.lowercaseString;
            if ([n containsString:@"albert"] || [n containsString:@"bad news"] || [n containsString:@"bahh"] ||
                [n containsString:@"bells"] || [n containsString:@"boing"] || [n containsString:@"bubbles"] ||
                [n containsString:@"cellos"] || [n containsString:@"wobble"] || [n containsString:@"good news"] ||
                [n containsString:@"jester"] || [n containsString:@"organ"] || [n containsString:@"superstar"] ||
                [n containsString:@"trinoids"] || [n containsString:@"whisper"] || [n containsString:@"zarvox"] ||
                [n containsString:@"eddy"] || [n containsString:@"flo"] || [n containsString:@"grandma"] ||
                [n containsString:@"grandpa"] || [n containsString:@"reed"] || [n containsString:@"rocko"] ||
                [n containsString:@"sandy"] || [n containsString:@"shelley"]) {
                continue;
            }
        }
        [list addObject:v];
    }
    [list sortUsingComparator:^NSComparisonResult(AVSpeechSynthesisVoice *a, AVSpeechSynthesisVoice *b) {
        BOOL pa = [self isPersonalVoice:a], pb = [self isPersonalVoice:b];
        if (pa != pb) return pa ? NSOrderedAscending : NSOrderedDescending;
        if (a.quality != b.quality) return a.quality > b.quality ? NSOrderedAscending : NSOrderedDescending;
        NSComparisonResult lc = [a.language compare:b.language];
        if (lc != NSOrderedSame) return lc;
        return [a.name compare:b.name];
    }];
    return list;
}

- (void)checkLocalVoiceServerHealth:(void (^)(BOOL, NSString *))completion {
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@/health", SrutiConfig.shared.voiceServerBaseURL]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:1.5];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSHTTPURLResponse *http = [resp isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)resp : nil;
        if (err || !data || http.statusCode != 200) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(NO, nil); });
            return;
        }
        NSDictionary *obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *engine = ([obj isKindOfClass:[NSDictionary class]] && [obj[@"engine"] isKindOfClass:[NSString class]]) ? obj[@"engine"] : @"MLX Voice Clone";
        dispatch_async(dispatch_get_main_queue(), ^{ completion(YES, engine); });
    }] resume];
}

- (NSString *)cleanTextForSpeech:(NSString *)text {
    if (text.length == 0) return @"";
    NSRegularExpression *codeRe = [NSRegularExpression regularExpressionWithPattern:@"```[\\s\\S]*?```" options:0 error:nil];
    NSString *s1 = [codeRe stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0, text.length) withTemplate:@"程式碼已顯示在畫面上。"];
    NSRegularExpression *mdRe = [NSRegularExpression regularExpressionWithPattern:@"[#*`_>]" options:0 error:nil];
    return [[mdRe stringByReplacingMatchesInString:s1 options:0 range:NSMakeRange(0, s1.length) withTemplate:@""]
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (BOOL)isCJKChar:(unichar)c {
    return (c >= 0x4E00 && c <= 0x9FFF) || (c >= 0x3400 && c <= 0x4DBF) || (c >= 0xF900 && c <= 0xFAFF);
}

- (BOOL)isLatinLetter:(unichar)c {
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= 0x00C0 && c <= 0x024F);
}

- (NSString *)classifyLatinSpan:(NSString *)span precedingContext:(NSString *)ctx {
    BOOL hasGermanUmlaut = NO;
    for (NSUInteger i = 0; i < span.length; i++) {
        unichar c = [span characterAtIndex:i];
        if (c == 0x00E4 || c == 0x00F6 || c == 0x00FC || c == 0x00DF || c == 0x00C4 || c == 0x00D6 || c == 0x00DC) {
            hasGermanUmlaut = YES;
            break;
        }
    }
    if (hasGermanUmlaut) return @"de";

    // Check immediate preceding Chinese context cues (e.g. "德語說..." vs "英文叫...")
    if (ctx.length > 0) {
        NSString *tail = ctx.length > 18 ? [ctx substringFromIndex:ctx.length - 18] : ctx;
        NSInteger lastDe = -1, lastEn = -1;
        for (NSString *kw in @[@"德語", @"德文", @"德语", @"德國", @"德国", @"deutsch"]) {
            NSRange r = [tail rangeOfString:kw options:NSBackwardsSearch | NSCaseInsensitiveSearch];
            if (r.location != NSNotFound && (NSInteger)r.location > lastDe) lastDe = (NSInteger)r.location;
        }
        for (NSString *kw in @[@"英語", @"英文", @"英语", @"英式", @"英國", @"英国", @"english"]) {
            NSRange r = [tail rangeOfString:kw options:NSBackwardsSearch | NSCaseInsensitiveSearch];
            if (r.location != NSNotFound && (NSInteger)r.location > lastEn) lastEn = (NSInteger)r.location;
        }
        if (lastDe > lastEn) return @"de";
        if (lastEn > lastDe) return @"en";
    }

    NSSet<NSString *> *deWords = [NSSet setWithArray:@[
        @"der", @"die", @"das", @"und", @"ist", @"nicht", @"mit", @"auf", @"ein", @"eine",
        @"einen", @"einem", @"einer", @"ich", @"du", @"er", @"sie", @"es", @"wir", @"ihr",
        @"von", @"zu", @"zum", @"zur", @"den", @"dem", @"des", @"sich", @"auch", @"als",
        @"bei", @"aus", @"nach", @"oder", @"aber", @"hallo", @"danke", @"bitte", @"guten",
        @"morgen", @"abend", @"tag", @"sehr", @"gut", @"wunderbar", @"wirklich", @"heute",
        @"hier", @"mein", @"meine", @"dein", @"deine", @"sind", @"wird", @"haben", @"kann",
        @"wie", @"was", @"warum", @"weil", @"dass", @"noch", @"schon", @"immer", @"wieder",
        @"dies", @"diese", @"dieser", @"welt", @"wort", @"sprache", @"buch", @"zeit", @"leben",
        @"mensch", @"geist", @"sinn", @"kunst", @"geschichte", @"wissenschaft", @"philologie",
        @"philosophie", @"literatur", @"grammatik", @"bedeutung", @"beispiel", @"idee", @"frage"
    ]];
    NSSet<NSString *> *enWords = [NSSet setWithArray:@[
        @"the", @"and", @"is", @"are", @"was", @"were", @"not", @"with", @"for", @"this",
        @"that", @"you", @"your", @"we", @"they", @"have", @"has", @"can", @"will", @"would",
        @"what", @"how", @"why", @"hello", @"good", @"morning", @"thank", @"thanks", @"please",
        @"very", @"here", @"today", @"from", @"about", @"into", @"their", @"there", @"which"
    ]];

    NSArray<NSString *> *tokens = [[span.lowercaseString componentsSeparatedByCharactersInSet:NSCharacterSet.letterCharacterSet.invertedSet]
                                   filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    NSInteger deScore = 0, enScore = 0;
    for (NSString *tok in tokens) {
        if ([deWords containsObject:tok]) deScore += 2;
        if ([enWords containsObject:tok]) enScore += 2;
        if (tok.length >= 6 && ([tok hasSuffix:@"ung"] || [tok hasSuffix:@"ungen"] ||
                                [tok hasSuffix:@"heit"] || [tok hasSuffix:@"heiten"] ||
                                [tok hasSuffix:@"keit"] || [tok hasSuffix:@"keiten"] ||
                                [tok hasSuffix:@"schaft"] || [tok hasSuffix:@"schaften"] ||
                                [tok hasSuffix:@"ieren"] || [tok hasSuffix:@"lich"] ||
                                [tok hasSuffix:@"isch"] || [tok hasSuffix:@"ische"])) {
            deScore += 2;
        } else if (tok.length >= 5 && [tok containsString:@"sch"]) {
            deScore += 1;
        }
    }
    if (deScore > enScore && deScore >= 2) return @"de";
    if (enScore > deScore) return @"en";
    if (deScore > 0 && [SrutiConfig.shared.localeIdentifier hasPrefix:@"de"]) return @"de";
    return @"en";
}

- (NSString *)detectLanguageCode:(NSString *)cleaned {
    NSUInteger cjk = 0;
    for (NSUInteger i = 0; i < cleaned.length; i++) {
        if ([self isCJKChar:[cleaned characterAtIndex:i]]) cjk++;
    }
    if (cjk >= 2 || (cleaned.length > 0 && cjk > cleaned.length / 6)) return @"zh";
    return [self classifyLatinSpan:cleaned precedingContext:@""];
}

- (NSString *)edgeVoiceForLang:(NSString *)lang {
    SrutiConfig *cfg = SrutiConfig.shared;
    if ([lang isEqualToString:@"de"]) return cfg.edgeVoiceDe;
    if ([lang isEqualToString:@"en"]) return cfg.edgeVoiceEn;
    return cfg.edgeVoiceName.length > 0 ? cfg.edgeVoiceName : @"zh-CN-XiaoxiaoNeural";
}

- (NSArray<NSDictionary<NSString *, NSString *> *> *)splitIntoLanguageSpans:(NSString *)text {
    // 1. Tokenize into alternating CJK vs Latin chunks
    NSMutableArray<NSMutableDictionary *> *raw = [NSMutableArray array];
    NSUInteger n = text.length;
    NSUInteger i = 0;
    while (i < n) {
        unichar c = [text characterAtIndex:i];
        BOOL cjk = [self isCJKChar:c];
        BOOL lat = [self isLatinLetter:c];
        if (!cjk && !lat) {
            // Attach punctuation/spaces/digits to the previous chunk (or start a neutral chunk)
            NSUInteger j = i + 1;
            while (j < n && ![self isCJKChar:[text characterAtIndex:j]] && ![self isLatinLetter:[text characterAtIndex:j]]) j++;
            NSString *seg = [text substringWithRange:NSMakeRange(i, j - i)];
            if (raw.count > 0) {
                raw.lastObject[@"text"] = [raw.lastObject[@"text"] stringByAppendingString:seg];
            } else {
                [raw addObject:[@{@"kind": @"other", @"text": seg} mutableCopy]];
            }
            i = j;
            continue;
        }
        NSString *kind = cjk ? @"zh" : @"lat";
        NSUInteger j = i + 1;
        while (j < n) {
            unichar cj = [text characterAtIndex:j];
            if (cjk) {
                if ([self isLatinLetter:cj]) break;
            } else {
                if ([self isCJKChar:cj]) break;
            }
            j++;
        }
        NSString *seg = [text substringWithRange:NSMakeRange(i, j - i)];
        if (raw.count == 1 && [raw[0][@"kind"] isEqualToString:@"other"]) {
            raw[0][@"kind"] = kind;
            raw[0][@"text"] = [raw[0][@"text"] stringByAppendingString:seg];
        } else if (raw.count > 0 && [raw.lastObject[@"kind"] isEqualToString:kind]) {
            raw.lastObject[@"text"] = [raw.lastObject[@"text"] stringByAppendingString:seg];
        } else {
            [raw addObject:[@{@"kind": kind, @"text": seg} mutableCopy]];
        }
        i = j;
    }

    // 2. Keep trivial short Latin fragments (<= 2 ASCII letters, no umlaut) attached to neighboring CJK
    NSMutableArray<NSMutableDictionary *> *merged = [NSMutableArray array];
    for (NSMutableDictionary *item in raw) {
        NSString *kind = item[@"kind"];
        NSString *seg = item[@"text"];
        if ([kind isEqualToString:@"lat"]) {
            NSUInteger latCount = 0;
            BOOL hasUmlaut = NO;
            for (NSUInteger k = 0; k < seg.length; k++) {
                unichar ck = [seg characterAtIndex:k];
                if ([self isLatinLetter:ck]) latCount++;
                if (ck == 0x00E4 || ck == 0x00F6 || ck == 0x00FC || ck == 0x00DF || ck == 0x00C4 || ck == 0x00D6 || ck == 0x00DC) hasUmlaut = YES;
            }
            if (latCount <= 2 && !hasUmlaut && merged.count > 0 && [merged.lastObject[@"kind"] isEqualToString:@"zh"]) {
                merged.lastObject[@"text"] = [merged.lastObject[@"text"] stringByAppendingString:seg];
                continue;
            }
        }
        if (merged.count > 0 && [merged.lastObject[@"kind"] isEqualToString:kind]) {
            merged.lastObject[@"text"] = [merged.lastObject[@"text"] stringByAppendingString:seg];
        } else {
            [merged addObject:item];
        }
    }

    // 3. Classify each Latin span as English (UK) or German (splitting comma clauses if EN+DE mix inside one Latin span)
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *result = [NSMutableArray array];
    NSString *prevZh = @"";
    NSCharacterSet *trimSet = [NSCharacterSet characterSetWithCharactersInString:@" \t\n\r（）()「」『』《》\"'"];
    for (NSMutableDictionary *item in merged) {
        NSString *kind = item[@"kind"];
        NSString *seg = [item[@"text"] stringByTrimmingCharactersInSet:trimSet];
        if (seg.length == 0 || [seg rangeOfCharacterFromSet:NSCharacterSet.alphanumericCharacterSet].location == NSNotFound) {
            continue;
        }
        if ([kind isEqualToString:@"zh"] || [kind isEqualToString:@"other"]) {
            [result addObject:@{@"lang": @"zh", @"text": seg, @"voice": [self edgeVoiceForLang:@"zh"]}];
            prevZh = seg;
        } else {
            // Check if a Latin span mixes EN and DE across clause punctuation (, ; ? !)
            NSRegularExpression *clauseRe = [NSRegularExpression regularExpressionWithPattern:@"[^,;?!]+[,;?!]?" options:0 error:nil];
            NSArray<NSTextCheckingResult *> *matches = [clauseRe matchesInString:seg options:0 range:NSMakeRange(0, seg.length)];
            if (matches.count > 1 && prevZh.length == 0) {
                NSMutableArray<NSDictionary<NSString *, NSString *> *> *parts = [NSMutableArray array];
                for (NSTextCheckingResult *m in matches) {
                    NSString *sub = [[seg substringWithRange:m.range] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                    if (sub.length == 0) continue;
                    NSString *subLang = [self classifyLatinSpan:sub precedingContext:@""];
                    if (parts.count > 0 && [parts.lastObject[@"lang"] isEqualToString:subLang]) {
                        NSMutableDictionary *prev = [parts.lastObject mutableCopy];
                        prev[@"text"] = [NSString stringWithFormat:@"%@ %@", prev[@"text"], sub];
                        parts[parts.count - 1] = prev;
                    } else {
                        [parts addObject:@{@"lang": subLang, @"text": sub, @"voice": [self edgeVoiceForLang:subLang]}];
                    }
                }
                [result addObjectsFromArray:parts];
            } else {
                NSString *lang = [self classifyLatinSpan:seg precedingContext:prevZh];
                [result addObject:@{@"lang": lang, @"text": seg, @"voice": [self edgeVoiceForLang:lang]}];
            }
            prevZh = @"";
        }
    }
    return result;
}

// MARK: Public speaking API (sentence-pipelined)

- (void)speak:(NSString *)text {
    [self beginUtterance];
    [self feedText:text];
    [self endUtterance];
}

- (void)beginUtterance {
    [self stop];
    SrutiConfig *cfg = SrutiConfig.shared;
    _utteranceOpen = YES;
    _useClone = cfg.useLocalVoiceClone;
    _useEdge = (!_useClone && cfg.edgeVoiceName.length > 0 && cfg.edgeTTSBinaryPath.length > 0);
    _textBuffer = [NSMutableString string];
    _sentenceQueue = [NSMutableArray array];
    _edgeSlots = [NSMutableArray array];
    _edgeActiveTasks = [NSMutableArray array];
    _spokeFirst = NO;
    _cloneRequestsStarted = 0;
}

- (void)feedText:(NSString *)delta {
    if (!_utteranceOpen || delta.length == 0) return;
    [_textBuffer appendString:delta];
    [self extractSentencesFinal:NO];
}

- (void)endUtterance {
    if (!_utteranceOpen) return;
    [self extractSentencesFinal:YES];
    _utteranceOpen = NO;
    [self pumpQueue];
    [self finishIfDone];
}

- (void)extractSentencesFinal:(BOOL)final {
    NSCharacterSet *ws = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    while (_textBuffer.length > 0) {
        NSString *buf = _textBuffer;
        // Never split inside an unterminated ``` code fence
        NSUInteger fences = [buf componentsSeparatedByString:@"```"].count - 1;
        if (fences % 2 == 1 && !final) return;
        NSUInteger n = buf.length;
        NSInteger cut = -1;
        for (NSUInteger i = 0; i < n; i++) {
            unichar c = [buf characterAtIndex:i];
            BOOL strong = (c == 0x3002 || c == 0xFF01 || c == 0xFF1F || c == 0xFF1B || c == '\n' || c == '!' || c == '?' || c == ';');
            BOOL dot = (c == '.' && i + 1 < n && [ws characterIsMember:[buf characterAtIndex:i + 1]]);
            // Cut the very first clause early at a comma so audio can start sooner
            BOOL comma = (!_spokeFirst && i >= 8 && (c == 0xFF0C || c == 0x3001 || c == ','));
            if (strong || dot || comma) { cut = (NSInteger)i; break; }
        }
        if (cut < 0) {
            if (!final) return;
            cut = (NSInteger)n - 1;
        }
        NSUInteger end = (NSUInteger)cut + 1;
        while (end < n) {
            unichar c = [buf characterAtIndex:end];
            if (c == 0x300D || c == 0x300F || c == 0x201D || c == ')' || c == 0xFF09 || c == '"') end++;
            else break;
        }
        NSString *piece = [buf substringToIndex:end];
        [_textBuffer deleteCharactersInRange:NSMakeRange(0, end)];
        [self enqueueSentence:piece];
    }
}

- (void)enqueueSentence:(NSString *)raw {
    NSString *s = [self cleanTextForSpeech:[[SrutiPersonalStore shared] applyReplacementsToText:raw]];
    if (s.length == 0) return;
    if ([s rangeOfCharacterFromSet:NSCharacterSet.alphanumericCharacterSet].location == NSNotFound) return;
    if (!_spokeFirst && self.onStateChange) self.onStateChange(YES);
    _spokeFirst = YES;
    if (_useEdge) {
        NSArray<NSDictionary<NSString *, NSString *> *> *spans = [self splitIntoLanguageSpans:s];
        for (NSDictionary<NSString *, NSString *> *sp in spans) {
            // Merge with the last still-pending slot ONLY if it uses the exact same voice and stays short
            NSMutableDictionary *last = _edgeSlots.lastObject;
            if (last && [last[@"state"] isEqualToString:@"pending"] &&
                [last[@"voice"] isEqualToString:sp[@"voice"]] &&
                ((NSString *)last[@"text"]).length + sp[@"text"].length <= 140) {
                NSString *sep = [sp[@"lang"] isEqualToString:@"zh"] ? @"" : @" ";
                last[@"text"] = [NSString stringWithFormat:@"%@%@%@", last[@"text"], sep, sp[@"text"]];
            } else {
                [_edgeSlots addObject:[@{
                    @"text": sp[@"text"],
                    @"voice": sp[@"voice"],
                    @"lang": sp[@"lang"],
                    @"state": @"pending"
                } mutableCopy]];
            }
        }
        [self pumpQueue];
    } else if (_useClone) {
        [_sentenceQueue addObject:s];
        [self pumpQueue];
    } else {
        [self speakWithSystemVoice:s];
    }
}

// MARK: Streaming clone & ordered parallel Edge neural TTS playback

- (void)pumpQueue {
    if (_useEdge) {
        [self pumpEdgeSlots];
        return;
    }
    if (!_useClone || _requestInFlight || _sentenceQueue.count == 0) return;
    NSMutableString *batch = [NSMutableString stringWithString:_sentenceQueue.firstObject];
    [_sentenceQueue removeObjectAtIndex:0];
    // Keep the first request tiny for a fast start; batch later sentences to reduce per-request overhead
    if (_cloneRequestsStarted > 0) {
        while (_sentenceQueue.count > 0 && batch.length + _sentenceQueue.firstObject.length <= 140) {
            [batch appendString:_sentenceQueue.firstObject];
            [_sentenceQueue removeObjectAtIndex:0];
        }
    }
    _cloneRequestsStarted++;
    [self startCloneRequest:batch];
}

- (void)pumpEdgeSlots {
    // 1. Play head slot as soon as it is ready (strictly in order)
    while (!_player && _edgeSlots.count > 0) {
        NSMutableDictionary *head = _edgeSlots.firstObject;
        NSString *st = head[@"state"];
        if ([st isEqualToString:@"ready"]) {
            NSData *clip = head[@"data"];
            [_edgeSlots removeObjectAtIndex:0];
            NSError *err = nil;
            _player = [[AVAudioPlayer alloc] initWithData:clip error:&err];
            if (_player && !err) {
                _player.delegate = self;
                [_player prepareToPlay];
                [_player play];
                break;
            }
            _player = nil;
        } else if ([st isEqualToString:@"failed"]) {
            NSString *fallbackText = head[@"text"];
            [_edgeSlots removeObjectAtIndex:0];
            if (fallbackText.length > 0) [self speakWithSystemVoice:fallbackText];
            break;
        } else {
            break; // Head is still fetching
        }
    }

    // 2. Launch up to 3 concurrent edge-tts fetches in order so language switches are gapless
    for (NSMutableDictionary *slot in _edgeSlots) {
        if (_edgeActiveTasks.count >= 3) break;
        if ([slot[@"state"] isEqualToString:@"pending"]) {
            [self startEdgeFetchSlot:slot];
        }
    }
}

- (void)startEdgeFetchSlot:(NSMutableDictionary *)slot {
    SrutiConfig *cfg = SrutiConfig.shared;
    NSString *bin = cfg.edgeTTSBinaryPath;
    NSString *voice = slot[@"voice"];
    NSString *text = slot[@"text"];
    if (bin.length == 0 || voice.length == 0 || text.length == 0) {
        slot[@"state"] = @"failed";
        [self pumpEdgeSlots];
        [self finishIfDone];
        return;
    }
    int pct = (int)lroundf((cfg.speechRateMultiplier - 1.0f) * 100.0f);
    NSString *rateArg = [NSString stringWithFormat:@"%@%d%%", (pct >= 0 ? @"+" : @""), pct];
    NSUInteger gen = _streamGeneration;
    slot[@"state"] = @"fetching";

    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:bin];
    NSString *uid = NSUUID.UUID.UUIDString;
    NSString *txtPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"sruti_%@.txt", uid]];
    NSString *mp3Path = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"sruti_%@.mp3", uid]];
    [text writeToFile:txtPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    task.arguments = @[@"--no-progress", @"--voice", voice, @"--rate", rateArg, @"--file", txtPath, @"--write-media", mp3Path];
    task.standardOutput = [NSFileHandle fileHandleWithNullDevice];
    task.standardError = [NSFileHandle fileHandleWithNullDevice];
    [_edgeActiveTasks addObject:task];

    __weak typeof(self) ws = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *launchErr = nil;
        NSData *mp3Data = nil;
        if ([task launchAndReturnError:&launchErr]) {
            [task waitUntilExit];
            if (task.terminationStatus == 0) {
                mp3Data = [NSData dataWithContentsOfFile:mp3Path];
            }
        }
        [NSFileManager.defaultManager removeItemAtPath:txtPath error:nil];
        [NSFileManager.defaultManager removeItemAtPath:mp3Path error:nil];

        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(ws) s = ws;
            if (!s || gen != s->_streamGeneration) return;
            [s->_edgeActiveTasks removeObject:task];
            if (mp3Data.length > 200) {
                slot[@"data"] = mp3Data;
                slot[@"state"] = @"ready";
            } else {
                slot[@"state"] = @"failed";
                if (s.onNotice) s.onNotice(@"網路語音暫無法連線，已自動改用離線系統語音");
            }
            [s pumpEdgeSlots];
            [s finishIfDone];
        });
    });
}

- (BOOL)ensureStreamEngine {
    if (_streamEngine && _streamNode) return YES;
    _streamFormat = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:24000 channels:1 interleaved:NO];
    _streamEngine = [[AVAudioEngine alloc] init];
    _streamNode = [[AVAudioPlayerNode alloc] init];
    [_streamEngine attachNode:_streamNode];
    [_streamEngine connect:_streamNode to:_streamEngine.mainMixerNode format:_streamFormat];
    NSError *err = nil;
    if (![_streamEngine startAndReturnError:&err]) {
        _streamEngine = nil;
        _streamNode = nil;
        return NO;
    }
    [_streamNode play];
    _pendingBuffers = 0;
    return YES;
}

- (void)startCloneRequest:(NSString *)text {
    if (![self ensureStreamEngine]) {
        [self cloneRequestFailedWithText:text];
        return;
    }
    SrutiConfig *cfg = SrutiConfig.shared;
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@/v1/audio/speech/stream", cfg.voiceServerBaseURL]];
    NSMutableDictionary *payload = [@{ @"input": text, @"speed": @(cfg.speechRateMultiplier), @"interval": @0.8 } mutableCopy];
    if ([NSFileManager.defaultManager fileExistsAtPath:cfg.voiceCloneWavURL.path]) {
        payload[@"ref_audio"] = cfg.voiceCloneWavURL.path;
        NSString *refTxt = [NSString stringWithContentsOfURL:cfg.voiceCloneTextURL encoding:NSUTF8StringEncoding error:nil];
        if (refTxt.length > 0) payload[@"ref_text"] = [refTxt stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30.0];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];

    if (!_streamSession) {
        NSURLSessionConfiguration *c = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        c.timeoutIntervalForRequest = 30.0;
        c.timeoutIntervalForResource = 600.0;
        _streamSession = [NSURLSession sessionWithConfiguration:c delegate:self delegateQueue:NSOperationQueue.mainQueue];
    }
    _requestInFlight = YES;
    _requestGotAudio = NO;
    _currentRequestText = text;
    _pcmCarry = [NSMutableData data];
    _streamTask = [_streamSession dataTaskWithRequest:req];
    _streamTask.taskDescription = [NSString stringWithFormat:@"%lu", (unsigned long)_streamGeneration];
    [_streamTask resume];
}

- (BOOL)isCurrentStreamTask:(NSURLSessionTask *)task {
    return task == _streamTask && [task.taskDescription isEqualToString:[NSString stringWithFormat:@"%lu", (unsigned long)_streamGeneration]];
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask
 didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    (void)session;
    NSHTTPURLResponse *http = [response isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)response : nil;
    if (![self isCurrentStreamTask:dataTask]) { completionHandler(NSURLSessionResponseCancel); return; }
    if (http.statusCode != 200) {
        completionHandler(NSURLSessionResponseCancel);
        _streamTask = nil;
        [self cloneRequestFailedWithText:_currentRequestText];
        return;
    }
    completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
    (void)session;
    if (![self isCurrentStreamTask:dataTask] || !_streamNode) return;
    [_pcmCarry appendData:data];
    NSUInteger usable = _pcmCarry.length & ~(NSUInteger)1; // whole int16 samples only
    if (usable < 2) return;
    AVAudioFrameCount frames = (AVAudioFrameCount)(usable / 2);
    AVAudioPCMBuffer *buf = [[AVAudioPCMBuffer alloc] initWithPCMFormat:_streamFormat frameCapacity:frames];
    buf.frameLength = frames;
    const int16_t *src = (const int16_t *)_pcmCarry.bytes;
    float *dst = buf.floatChannelData[0];
    for (AVAudioFrameCount i = 0; i < frames; i++) dst[i] = (float)src[i] / 32768.0f;
    [_pcmCarry replaceBytesInRange:NSMakeRange(0, usable) withBytes:NULL length:0];

    _requestGotAudio = YES;
    _pendingBuffers++;
    NSUInteger gen = _streamGeneration;
    __weak typeof(self) ws = self;
    [_streamNode scheduleBuffer:buf completionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(ws) s = ws;
            if (!s || gen != s->_streamGeneration) return;
            s->_pendingBuffers--;
            [s finishIfDone];
        });
    }];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    (void)session;
    if (![self isCurrentStreamTask:task]) return;
    if (error && error.code == NSURLErrorCancelled) return;
    _streamTask = nil;
    _requestInFlight = NO;
    if (!_requestGotAudio) {
        [self cloneRequestFailedWithText:_currentRequestText];
        return;
    }
    // Fetch the next sentence immediately while the current audio is still playing
    [self pumpQueue];
    [self finishIfDone];
}

- (void)cloneRequestFailedWithText:(NSString *)text {
    _requestInFlight = NO;
    _useClone = NO; // fall back to system voice for the rest of this utterance
    if (self.onNotice) self.onNotice(@"本機克隆語音服務無回應，已自動改用系統語音朗讀");
    if (text.length > 0) [self speakWithSystemVoice:text];
    for (NSString *rest in _sentenceQueue) [self speakWithSystemVoice:rest];
    [_sentenceQueue removeAllObjects];
    [self finishIfDone];
}

- (void)finishIfDone {
    if (_utteranceOpen || _requestInFlight || _edgeActiveTasks.count > 0 || _sentenceQueue.count > 0 || _edgeSlots.count > 0 || _player != nil || _pendingBuffers > 0 || _liveUtterances.count > 0) return;
    if (_streamEngine) [self teardownStream];
    if (self.onStateChange) self.onStateChange(NO);
}

- (void)teardownStream {
    _streamGeneration++;
    [_streamTask cancel];
    _streamTask = nil;
    if (_streamNode) [_streamNode stop];
    if (_streamEngine.isRunning) [_streamEngine stop];
    _streamNode = nil;
    _streamEngine = nil;
    _pcmCarry = nil;
    _pendingBuffers = 0;
    _requestInFlight = NO;
}


- (AVSpeechSynthesisVoice *)bestSystemVoiceForText:(NSString *)cleaned {
    NSString *lang = [self detectLanguageCode:cleaned];
    NSString *savedId = SrutiConfig.shared.voiceIdentifier;
    if (savedId.length > 0) {
        AVSpeechSynthesisVoice *picked = [AVSpeechSynthesisVoice voiceWithIdentifier:savedId];
        if (!picked && [savedId containsString:@"personalvoice"] && self.onNotice) {
            NSString *st = @"未知";
            if (@available(macOS 14.0, *)) {
                switch (AVSpeechSynthesizer.personalVoiceAuthorizationStatus) {
                    case AVSpeechSynthesisPersonalVoiceAuthorizationStatusAuthorized: st = @"已授權但系統未提供此聲音"; break;
                    case AVSpeechSynthesisPersonalVoiceAuthorizationStatusDenied: st = @"被拒絕"; break;
                    case AVSpeechSynthesisPersonalVoiceAuthorizationStatusUnsupported: st = @"不支援"; break;
                    default: st = @"尚未授權"; break;
                }
            }
            self.onNotice([NSString stringWithFormat:@"個人聲音無法使用（%@），已改用系統語音 · 請重新點「授權 Apple 個人聲音」", st]);
        }
        if (picked) {
            BOOL textIsZh = [lang isEqualToString:@"zh"];
            BOOL voiceIsZh = [picked.language hasPrefix:@"zh"];
            // Avoid macOS Personal Voice staying silent when fed a mismatched script (e.g. Chinese text on en-US Personal Voice)
            if (!textIsZh || voiceIsZh) {
                return picked;
            }
            if (self.onNotice) {
                self.onNotice([NSString stringWithFormat:@"提示：所選音色為 %@，中文回覆已改用系統中文朗讀", picked.language]);
            }
        }
    }
    NSArray<NSString *> *prefLangs = [lang isEqualToString:@"zh"]
        ? @[SrutiConfig.shared.localeIdentifier, @"zh-TW", @"zh-CN"]
        : @[SrutiConfig.shared.localeIdentifier, @"en-US", @"de-DE"];

    AVSpeechSynthesisVoice *best = nil;
    NSInteger bestScore = -1;
    for (AVSpeechSynthesisVoice *v in [SrutiSpeaker curatedVoices]) {
        BOOL match = NO;
        for (NSString *pl in prefLangs) {
            if ([v.language isEqualToString:pl]) { match = YES; break; }
        }
        if (!match) continue;
        NSInteger score = 0;
        if (v.quality == AVSpeechSynthesisVoiceQualityPremium) score += 300;
        else if (v.quality == AVSpeechSynthesisVoiceQualityEnhanced) score += 200;
        if ([v.language isEqualToString:prefLangs[0]]) score += 20;
        if ([v.name.lowercaseString containsString:@"siri"]) score += 15;
        if (score > bestScore) { bestScore = score; best = v; }
    }
    if (best) return best;
    return [lang isEqualToString:@"zh"]
        ? ([AVSpeechSynthesisVoice voiceWithLanguage:@"zh-TW"] ?: [AVSpeechSynthesisVoice voiceWithLanguage:@"zh-CN"])
        : ([AVSpeechSynthesisVoice voiceWithLanguage:SrutiConfig.shared.localeIdentifier] ?: [AVSpeechSynthesisVoice voiceWithLanguage:@"en-US"]);
}

- (void)speakWithSystemVoice:(NSString *)cleaned {
    AVSpeechUtterance *utt = [AVSpeechUtterance speechUtteranceWithString:cleaned];
    utt.voice = [self bestSystemVoiceForText:cleaned];
    float rate = AVSpeechUtteranceDefaultSpeechRate * SrutiConfig.shared.speechRateMultiplier;
    utt.rate = fminf(AVSpeechUtteranceMaximumSpeechRate, fmaxf(AVSpeechUtteranceMinimumSpeechRate, rate));
    if (!_liveUtterances) _liveUtterances = [NSMutableSet set];
    [_liveUtterances addObject:utt];
    if (self.onStateChange) self.onStateChange(YES);
    [_synth speakUtterance:utt]; // AVSpeechSynthesizer queues utterances in order
}

- (void)stop {
    _utteranceOpen = NO;
    [_sentenceQueue removeAllObjects];
    [_edgeSlots removeAllObjects];
    _textBuffer = nil;
    for (NSTask *t in _edgeActiveTasks) {
        if (t.isRunning) [t terminate];
    }
    [_edgeActiveTasks removeAllObjects];
    [self teardownStream];
    [_liveUtterances removeAllObjects];
    [_ttsTask cancel];
    _ttsTask = nil;
    if (_player.isPlaying) [_player stop];
    _player = nil;
    if (_greetingPlayer.isPlaying) [_greetingPlayer stop];
    _greetingPlayer = nil;
    _greetingCompletion = nil;
    _greetingUtterance = nil;
    if (_synth.isSpeaking) [_synth stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    if (self.onStateChange) self.onStateChange(NO);
}

// MARK: Instant Cached Siri-Style Wake Greeting

- (void)wakeGreetingSpecLang:(NSString **)outLang text:(NSString **)outText voice:(NSString **)outVoice cacheURL:(NSURL **)outURL {
    SrutiConfig *cfg = SrutiConfig.shared;
    NSString *loc = cfg.localeIdentifier ?: @"zh-TW";
    NSString *lang = @"zh";
    NSString *text = @"我在，請問要做什麼？";
    NSString *voice = cfg.edgeVoiceName.length > 0 ? cfg.edgeVoiceName : @"zh-CN-XiaoxiaoNeural";
    if ([loc hasPrefix:@"en"]) {
        lang = @"en";
        text = @"I'm here. What can I do for you?";
        voice = cfg.edgeVoiceEn;
    } else if ([loc hasPrefix:@"de"]) {
        lang = @"de";
        text = @"Ich bin da. Womit kann ich helfen?";
        voice = cfg.edgeVoiceDe;
    }
    [NSFileManager.defaultManager createDirectoryAtURL:cfg.configDirURL withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *cache = [cfg.configDirURL URLByAppendingPathComponent:[NSString stringWithFormat:@"wake_greeting_%@.mp3", lang]];
    if (outLang) *outLang = lang;
    if (outText) *outText = text;
    if (outVoice) *outVoice = voice;
    if (outURL) *outURL = cache;
}

- (void)prewarmWakeGreeting {
    SrutiConfig *cfg = SrutiConfig.shared;
    NSString *bin = cfg.edgeTTSBinaryPath;
    if (bin.length == 0) return;
    NSString *text = nil, *voice = nil;
    NSURL *cacheURL = nil;
    [self wakeGreetingSpecLang:nil text:&text voice:&voice cacheURL:&cacheURL];
    if ([NSFileManager.defaultManager fileExistsAtPath:cacheURL.path]) return;

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSString *uid = NSUUID.UUID.UUIDString;
        NSString *txtPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"sruti_greet_%@.txt", uid]];
        NSString *tmpMp3 = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"sruti_greet_%@.mp3", uid]];
        [text writeToFile:txtPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
        NSTask *task = [[NSTask alloc] init];
        task.executableURL = [NSURL fileURLWithPath:bin];
        task.arguments = @[@"--no-progress", @"--voice", voice, @"--rate", @"+6%", @"--file", txtPath, @"--write-media", tmpMp3];
        task.standardOutput = [NSFileHandle fileHandleWithNullDevice];
        task.standardError = [NSFileHandle fileHandleWithNullDevice];
        if ([task launchAndReturnError:nil]) {
            [task waitUntilExit];
            NSData *d = (task.terminationStatus == 0) ? [NSData dataWithContentsOfFile:tmpMp3] : nil;
            if (d.length > 200) [d writeToURL:cacheURL atomically:YES];
        }
        [NSFileManager.defaultManager removeItemAtPath:txtPath error:nil];
        [NSFileManager.defaultManager removeItemAtPath:tmpMp3 error:nil];
    });
}

- (void)playWakeGreetingWithCompletion:(void (^)(void))completion {
    [self stop];
    NSString *text = nil, *voice = nil;
    NSURL *cacheURL = nil;
    [self wakeGreetingSpecLang:nil text:&text voice:&voice cacheURL:&cacheURL];

    NSData *cached = [NSData dataWithContentsOfURL:cacheURL];
    if (cached.length > 200) {
        [self playGreetingAudioData:cached fallbackText:text completion:completion];
        return;
    }

    NSString *bin = SrutiConfig.shared.edgeTTSBinaryPath;
    if (bin.length == 0) {
        [self playGreetingWithSystemVoice:text completion:completion];
        return;
    }

    NSUInteger gen = _streamGeneration;
    __weak typeof(self) ws = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *uid = NSUUID.UUID.UUIDString;
        NSString *txtPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"sruti_greet_%@.txt", uid]];
        NSString *tmpMp3 = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"sruti_greet_%@.mp3", uid]];
        [text writeToFile:txtPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
        NSTask *task = [[NSTask alloc] init];
        task.executableURL = [NSURL fileURLWithPath:bin];
        task.arguments = @[@"--no-progress", @"--voice", voice, @"--rate", @"+6%", @"--file", txtPath, @"--write-media", tmpMp3];
        task.standardOutput = [NSFileHandle fileHandleWithNullDevice];
        task.standardError = [NSFileHandle fileHandleWithNullDevice];
        NSData *mp3 = nil;
        if ([task launchAndReturnError:nil]) {
            [task waitUntilExit];
            if (task.terminationStatus == 0) mp3 = [NSData dataWithContentsOfFile:tmpMp3];
        }
        [NSFileManager.defaultManager removeItemAtPath:txtPath error:nil];
        [NSFileManager.defaultManager removeItemAtPath:tmpMp3 error:nil];
        if (mp3.length > 200) [mp3 writeToURL:cacheURL atomically:YES];

        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(ws) s = ws;
            if (!s || gen != s->_streamGeneration) return;
            if (mp3.length > 200) {
                [s playGreetingAudioData:mp3 fallbackText:text completion:completion];
            } else {
                [s playGreetingWithSystemVoice:text completion:completion];
            }
        });
    });
}

- (void)playGreetingAudioData:(NSData *)data fallbackText:(NSString *)text completion:(void (^)(void))completion {
    NSError *err = nil;
    _greetingPlayer = [[AVAudioPlayer alloc] initWithData:data error:&err];
    if (!_greetingPlayer || err) {
        _greetingPlayer = nil;
        [self playGreetingWithSystemVoice:text completion:completion];
        return;
    }
    _greetingCompletion = [completion copy];
    _greetingPlayer.delegate = self;
    [_greetingPlayer prepareToPlay];
    if (self.onStateChange) self.onStateChange(YES);
    [_greetingPlayer play];
}

- (void)playGreetingWithSystemVoice:(NSString *)text completion:(void (^)(void))completion {
    AVSpeechUtterance *utt = [AVSpeechUtterance speechUtteranceWithString:text];
    utt.voice = [self bestSystemVoiceForText:text];
    utt.rate = AVSpeechUtteranceDefaultSpeechRate * 1.04f;
    _greetingUtterance = utt;
    _greetingCompletion = [completion copy];
    if (!_liveUtterances) _liveUtterances = [NSMutableSet set];
    [_liveUtterances addObject:utt];
    if (self.onStateChange) self.onStateChange(YES);
    [_synth speakUtterance:utt];
}

- (void)systemUtteranceEnded:(AVSpeechUtterance *)utterance {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (![self->_liveUtterances containsObject:utterance]) return; // stale callback from a stopped utterance
        [self->_liveUtterances removeObject:utterance];
        if (utterance == self->_greetingUtterance) {
            self->_greetingUtterance = nil;
            void (^cb)(void) = self->_greetingCompletion;
            self->_greetingCompletion = nil;
            [self finishIfDone];
            if (cb) cb();
            return;
        }
        [self finishIfDone];
    });
}

- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer didFinishSpeechUtterance:(AVSpeechUtterance *)utterance {
    (void)synthesizer;
    [self systemUtteranceEnded:utterance];
}

- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer didCancelSpeechUtterance:(AVSpeechUtterance *)utterance {
    (void)synthesizer;
    [self systemUtteranceEnded:utterance];
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    (void)flag;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (player == self->_greetingPlayer) {
            self->_greetingPlayer = nil;
            void (^cb)(void) = self->_greetingCompletion;
            self->_greetingCompletion = nil;
            if (self.onStateChange) self.onStateChange(NO);
            if (cb) cb();
            return;
        }
        self->_player = nil;
        [self pumpEdgeSlots];
        [self finishIfDone];
    });
}
@end

// MARK: - Apple macOS Tahoe Liquid Glass Runtime Bridge & Adaptive Helpers

@protocol SrutiNSGlassEffectView <NSObject>
@property (nonatomic, strong, nullable) NSView *contentView;
@property (nonatomic, assign) CGFloat cornerRadius;
@property (nonatomic, strong, nullable) NSColor *tintColor;
@property (nonatomic, assign) NSInteger style; // 0 = Regular, 1 = Clear
@property (nonatomic, assign) BOOL effectIsInteractive;
@end

@protocol SrutiNSGlassEffectContainerView <NSObject>
@property (nonatomic, strong, nullable) NSView *contentView;
@property (nonatomic, assign) CGFloat spacing;
@end

static BOOL SrutiIsDarkAppearance(NSAppearance *appearance) {
    NSAppearance *eff = appearance ?: NSApp.effectiveAppearance;
    NSAppearanceName best = [eff bestMatchFromAppearancesWithNames:@[NSAppearanceNameDarkAqua, NSAppearanceNameAqua]];
    return [best isEqualToString:NSAppearanceNameDarkAqua];
}

static NSColor *SrutiDynamicColor(NSColor *(^provider)(BOOL isDark)) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        return provider(SrutiIsDarkAppearance(appearance));
    }];
}

static NSImage *SrutiSymbolImage(NSString *name, CGFloat pointSize, NSFontWeight weight) {
    NSImage *img = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
    if (!img) return nil;
    NSImageSymbolConfiguration *cfg = [NSImageSymbolConfiguration configurationWithPointSize:pointSize weight:weight];
    return [img imageWithSymbolConfiguration:cfg] ?: img;
}

static NSView *SrutiCreateGlassView(NSRect frame, CGFloat cornerRadius, NSColor *tintColor, BOOL interactive, NSInteger style, NSView **outContentView) {
    Class glassCls = NSClassFromString(@"NSGlassEffectView");
    if (glassCls) {
        NSView<SrutiNSGlassEffectView> *glass = (NSView<SrutiNSGlassEffectView> *)[[glassCls alloc] initWithFrame:frame];
        glass.cornerRadius = cornerRadius;
        glass.style = style;
        if (tintColor) glass.tintColor = tintColor;
        if ([glass respondsToSelector:@selector(setEffectIsInteractive:)]) {
            glass.effectIsInteractive = interactive;
        }
        NSView *inner = [[NSView alloc] initWithFrame:glass.bounds];
        inner.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        glass.contentView = inner;
        if (outContentView) *outContentView = inner;
        return glass;
    }
    // Graceful macOS 13-15 fallback using NSVisualEffectView with continuous Apple squircle corners
    NSVisualEffectView *vev = [[NSVisualEffectView alloc] initWithFrame:frame];
    vev.material = (style == 1) ? NSVisualEffectMaterialPopover : NSVisualEffectMaterialHUDWindow;
    vev.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    vev.state = NSVisualEffectStateActive;
    vev.wantsLayer = YES;
    vev.layer.cornerRadius = cornerRadius;
    vev.layer.cornerCurve = kCACornerCurveContinuous;
    vev.layer.masksToBounds = YES;
    vev.layer.borderWidth = 0.75;
    vev.layer.borderColor = [NSColor.separatorColor colorWithAlphaComponent:0.35].CGColor;
    if (tintColor) {
        vev.layer.backgroundColor = [tintColor colorWithAlphaComponent:0.25].CGColor;
    }
    NSView *inner = [[NSView alloc] initWithFrame:vev.bounds];
    inner.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [vev addSubview:inner];
    if (outContentView) *outContentView = inner;
    return vev;
}

static NSView *SrutiCreateGlassContainer(NSRect frame, CGFloat spacing, NSView **outContentView) {
    Class containerCls = NSClassFromString(@"NSGlassEffectContainerView");
    if (containerCls) {
        NSView<SrutiNSGlassEffectContainerView> *container = (NSView<SrutiNSGlassEffectContainerView> *)[[containerCls alloc] initWithFrame:frame];
        container.spacing = spacing;
        NSView *inner = [[NSView alloc] initWithFrame:container.bounds];
        inner.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        container.contentView = inner;
        if (outContentView) *outContentView = inner;
        return container;
    }
    NSView *plain = [[NSView alloc] initWithFrame:frame];
    if (outContentView) *outContentView = plain;
    return plain;
}

// MARK: - Adaptive Rounded Surface Card (Concentric Inner Well)

@interface SrutiAdaptiveCardView : NSView
@property (nonatomic, assign) CGFloat cornerRadius;
@property (nonatomic, strong) NSColor *fillColor;
@property (nonatomic, strong) NSColor *strokeColor;
@property (nonatomic, assign) CGFloat borderWidth;
@end

@implementation SrutiAdaptiveCardView
- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.wantsLayer = YES;
        _cornerRadius = 14.0;
        _borderWidth = 0.5;
        _fillColor = SrutiDynamicColor(^NSColor *(BOOL isDark) {
            return isDark ? [NSColor colorWithCalibratedWhite:1.0 alpha:0.065]
                          : [NSColor colorWithCalibratedWhite:0.0 alpha:0.042];
        });
        _strokeColor = SrutiDynamicColor(^NSColor *(BOOL isDark) {
            return isDark ? [NSColor colorWithCalibratedWhite:1.0 alpha:0.12]
                          : [NSColor colorWithCalibratedWhite:0.0 alpha:0.08];
        });
        [self refreshLayerColors];
    }
    return self;
}
- (void)setCornerRadius:(CGFloat)cornerRadius {
    _cornerRadius = cornerRadius;
    self.layer.cornerRadius = cornerRadius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
}
- (void)setFillColor:(NSColor *)fillColor {
    _fillColor = fillColor;
    [self refreshLayerColors];
}
- (void)setStrokeColor:(NSColor *)strokeColor {
    _strokeColor = strokeColor;
    [self refreshLayerColors];
}
- (void)setBorderWidth:(CGFloat)borderWidth {
    _borderWidth = borderWidth;
    self.layer.borderWidth = borderWidth;
}
- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self refreshLayerColors];
}
- (void)refreshLayerColors {
    self.layer.cornerRadius = _cornerRadius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.masksToBounds = YES;
    self.layer.borderWidth = _borderWidth;
    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        self.layer.backgroundColor = self->_fillColor.CGColor;
        self.layer.borderColor = self->_strokeColor.CGColor;
    }];
}
@end

// MARK: - Interactive Liquid Glass Capsule / Circle Button

@interface SrutiGlassButton : NSView
@property (nonatomic, copy) void (^onClick)(void);
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *symbolName;
@property (nonatomic, strong, nullable) NSColor *glassTint;
@property (nonatomic, strong) NSColor *foregroundColor;
@property (nonatomic, assign) BOOL prominent;
@property (nonatomic, assign) BOOL circular;
- (instancetype)initWithTitle:(nullable NSString *)title
                     subtitle:(nullable NSString *)subtitle
                   symbolName:(nullable NSString *)symbol
                       height:(CGFloat)height
                    prominent:(BOOL)prominent
                     circular:(BOOL)circular;
- (void)flashConfirmationWithSymbol:(NSString *)symbol title:(NSString *)title;
@end

@implementation SrutiGlassButton {
    NSView *_glassView;
    NSView *_glassInner;
    NSView *_hoverOverlay;
    NSImageView *_iconView;
    NSTextField *_titleLabel;
    NSTextField *_subtitleLabel;
    NSStackView *_stack;
    CGFloat _height;
    BOOL _hovered;
    BOOL _pressed;
    NSString *_savedTitle;
    NSString *_savedSymbol;
    NSColor *_savedFg;
    NSUInteger _confirmToken;
}

- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(NSString *)subtitle
                   symbolName:(NSString *)symbol
                       height:(CGFloat)height
                    prominent:(BOOL)prominent
                     circular:(BOOL)circular {
    self = [super initWithFrame:NSMakeRect(0, 0, circular ? height : 80.0, height)];
    if (self) {
        _height = height;
        _title = [title copy];
        _subtitle = [subtitle copy];
        _symbolName = [symbol copy];
        _prominent = prominent;
        _circular = circular;
        _foregroundColor = prominent ? NSColor.whiteColor : NSColor.labelColor;
        self.wantsLayer = YES;
        self.translatesAutoresizingMaskIntoConstraints = NO;

        NSColor *initTint = prominent ? [NSColor.controlAccentColor colorWithAlphaComponent:0.86] : nil;
        _glassTint = initTint;

        NSView *inner = nil;
        _glassView = SrutiCreateGlassView(self.bounds, height / 2.0, initTint, YES, 0, &inner);
        _glassView.translatesAutoresizingMaskIntoConstraints = NO;
        _glassInner = inner;
        [self addSubview:_glassView];

        _hoverOverlay = [[NSView alloc] initWithFrame:self.bounds];
        _hoverOverlay.wantsLayer = YES;
        _hoverOverlay.layer.cornerRadius = height / 2.0;
        _hoverOverlay.layer.cornerCurve = kCACornerCurveContinuous;
        _hoverOverlay.layer.opacity = 0.0;
        _hoverOverlay.translatesAutoresizingMaskIntoConstraints = NO;
        [_glassInner addSubview:_hoverOverlay];

        NSMutableArray<NSView *> *parts = [NSMutableArray array];
        if (symbol.length > 0) {
            _iconView = [[NSImageView alloc] init];
            _iconView.image = SrutiSymbolImage(symbol, circular ? (height * 0.44) : 12.0, prominent ? NSFontWeightSemibold : NSFontWeightMedium);
            _iconView.contentTintColor = _foregroundColor;
            _iconView.translatesAutoresizingMaskIntoConstraints = NO;
            [parts addObject:_iconView];
        }
        if (title.length > 0 && !circular) {
            _titleLabel = [NSTextField labelWithString:title];
            _titleLabel.font = [NSFont systemFontOfSize:12.0 weight:(prominent ? NSFontWeightSemibold : NSFontWeightMedium)];
            _titleLabel.textColor = _foregroundColor;
            _titleLabel.lineBreakMode = NSLineBreakByClipping;
            [parts addObject:_titleLabel];
        }
        if (subtitle.length > 0 && !circular) {
            _subtitleLabel = [NSTextField labelWithString:subtitle];
            _subtitleLabel.font = [NSFont monospacedDigitSystemFontOfSize:10.5 weight:NSFontWeightMedium];
            _subtitleLabel.textColor = prominent ? [NSColor.whiteColor colorWithAlphaComponent:0.78] : NSColor.tertiaryLabelColor;
            [parts addObject:_subtitleLabel];
        }

        _stack = [NSStackView stackViewWithViews:parts];
        _stack.orientation = NSUserInterfaceLayoutOrientationHorizontal;
        _stack.alignment = NSLayoutAttributeCenterY;
        _stack.spacing = 5.0;
        _stack.translatesAutoresizingMaskIntoConstraints = NO;
        [_glassInner addSubview:_stack];

        CGFloat padX = circular ? 0.0 : (prominent ? 13.0 : 10.5);
        NSMutableArray<NSLayoutConstraint *> *constraints = [@[
            [self.heightAnchor constraintEqualToConstant:height],
            [_glassView.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_glassView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_glassView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_glassView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_hoverOverlay.topAnchor constraintEqualToAnchor:_glassInner.topAnchor],
            [_hoverOverlay.bottomAnchor constraintEqualToAnchor:_glassInner.bottomAnchor],
            [_hoverOverlay.leadingAnchor constraintEqualToAnchor:_glassInner.leadingAnchor],
            [_hoverOverlay.trailingAnchor constraintEqualToAnchor:_glassInner.trailingAnchor],
            [_stack.centerYAnchor constraintEqualToAnchor:_glassInner.centerYAnchor]
        ] mutableCopy];

        if (circular) {
            [constraints addObject:[self.widthAnchor constraintEqualToConstant:height]];
            [constraints addObject:[_stack.centerXAnchor constraintEqualToAnchor:_glassInner.centerXAnchor]];
        } else {
            [constraints addObject:[_stack.leadingAnchor constraintEqualToAnchor:_glassInner.leadingAnchor constant:padX]];
            [constraints addObject:[_stack.trailingAnchor constraintEqualToAnchor:_glassInner.trailingAnchor constant:-padX]];
        }
        [NSLayoutConstraint activateConstraints:constraints];

        NSTrackingArea *ta = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                          options:(NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                                            owner:self
                                                         userInfo:nil];
        [self addTrackingArea:ta];
        [self refreshAppearance];
    }
    return self;
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self refreshAppearance];
}

- (void)refreshAppearance {
    BOOL dark = SrutiIsDarkAppearance(self.effectiveAppearance);
    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        self->_hoverOverlay.layer.backgroundColor = (self->_prominent
            ? [NSColor colorWithCalibratedWhite:1.0 alpha:0.16]
            : (dark ? [NSColor colorWithCalibratedWhite:1.0 alpha:0.10] : [NSColor colorWithCalibratedWhite:0.0 alpha:0.06])).CGColor;
        if (!NSClassFromString(@"NSGlassEffectView")) {
            if (self->_glassTint) {
                self->_glassView.layer.backgroundColor = [self->_glassTint colorWithAlphaComponent:0.88].CGColor;
                self->_glassView.layer.borderColor = [NSColor.whiteColor colorWithAlphaComponent:0.20].CGColor;
            } else {
                self->_glassView.layer.backgroundColor = (dark ? [NSColor colorWithCalibratedWhite:1.0 alpha:0.10]
                                                               : [NSColor colorWithCalibratedWhite:1.0 alpha:0.65]).CGColor;
                self->_glassView.layer.borderColor = (dark ? [NSColor colorWithCalibratedWhite:1.0 alpha:0.16]
                                                           : [NSColor colorWithCalibratedWhite:0.0 alpha:0.10]).CGColor;
            }
        }
    }];
}

- (void)setGlassTint:(NSColor *)glassTint {
    _glassTint = glassTint;
    if ([_glassView respondsToSelector:@selector(setTintColor:)]) {
        [(id<SrutiNSGlassEffectView>)_glassView setTintColor:glassTint];
    }
    [self refreshAppearance];
}

- (void)setForegroundColor:(NSColor *)foregroundColor {
    _foregroundColor = foregroundColor;
    _iconView.contentTintColor = foregroundColor;
    _titleLabel.textColor = foregroundColor;
}

- (void)setTitle:(NSString *)title {
    _title = [title copy];
    _titleLabel.stringValue = title ?: @"";
}

- (void)setSubtitle:(NSString *)subtitle {
    _subtitle = [subtitle copy];
    _subtitleLabel.stringValue = subtitle ?: @"";
}

- (void)setSymbolName:(NSString *)symbolName {
    _symbolName = [symbolName copy];
    if (symbolName.length > 0) {
        _iconView.image = SrutiSymbolImage(symbolName, _circular ? (_height * 0.44) : 12.0, _prominent ? NSFontWeightSemibold : NSFontWeightMedium);
    }
}

- (void)flashConfirmationWithSymbol:(NSString *)symbol title:(NSString *)title {
    if (!_savedSymbol) {
        _savedSymbol = _symbolName;
        _savedTitle = _title;
        _savedFg = _foregroundColor;
    }
    _confirmToken++;
    NSUInteger tok = _confirmToken;
    self.symbolName = symbol;
    if (title.length > 0 && !_circular) self.title = title;
    self.foregroundColor = NSColor.systemGreenColor;

    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1400 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
        __strong typeof(ws) s = ws;
        if (!s || s->_confirmToken != tok) return;
        s.symbolName = s->_savedSymbol;
        if (!s->_circular) s.title = s->_savedTitle;
        s.foregroundColor = s->_savedFg;
        s->_savedSymbol = nil;
        s->_savedTitle = nil;
        s->_savedFg = nil;
    });
}

- (BOOL)mouseDownCanMoveWindow { return NO; }

- (void)updateInteractiveVisuals {
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.12;
        ctx.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        self->_hoverOverlay.layer.opacity = self->_pressed ? 0.85f : (self->_hovered ? 0.42f : 0.0f);
    }];
    if (self.layer) {
        CATransform3D t = CATransform3DIdentity;
        if (_pressed) {
            CGFloat cx = self.bounds.size.width * 0.5;
            CGFloat cy = self.bounds.size.height * 0.5;
            t = CATransform3DTranslate(t, cx, cy, 0.0);
            t = CATransform3DScale(t, 0.96, 0.96, 1.0);
            t = CATransform3DTranslate(t, -cx, -cy, 0.0);
        }
        [CATransaction begin];
        [CATransaction setAnimationDuration:0.10];
        self.layer.transform = t;
        [CATransaction commit];
    }
}

- (void)mouseEntered:(NSEvent *)event {
    (void)event;
    _hovered = YES;
    [self updateInteractiveVisuals];
}
- (void)mouseExited:(NSEvent *)event {
    (void)event;
    _hovered = NO;
    _pressed = NO;
    [self updateInteractiveVisuals];
}
- (void)mouseDown:(NSEvent *)event {
    (void)event;
    _pressed = YES;
    [self updateInteractiveVisuals];
}
- (void)mouseUp:(NSEvent *)event {
    NSPoint pt = [self convertPoint:event.locationInWindow fromView:nil];
    BOOL inside = NSPointInRect(pt, self.bounds);
    _pressed = NO;
    [self updateInteractiveVisuals];
    if (inside && self.onClick) self.onClick();
}
@end

// MARK: - Apple-Style Segmented Mode Capsule Switcher

@interface SrutiModeSegmentedPill : NSView
@property (nonatomic, assign) SrutiMode selectedMode;
@property (nonatomic, copy) void (^onSelectMode)(SrutiMode mode);
@end

@implementation SrutiModeSegmentedPill {
    NSView *_thumb;
    NSButton *_btnChat;
    NSButton *_btnDictate;
    NSLayoutConstraint *_thumbLeading;
    NSLayoutConstraint *_thumbWidth;
}

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.wantsLayer = YES;
        self.translatesAutoresizingMaskIntoConstraints = NO;

        _thumb = [[NSView alloc] init];
        _thumb.wantsLayer = YES;
        _thumb.layer.cornerRadius = 10.0;
        _thumb.layer.cornerCurve = kCACornerCurveContinuous;
        _thumb.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_thumb];

        _btnChat = [self makeSegment:@"對話" tag:SrutiModeAssistant];
        _btnDictate = [self makeSegment:@"聽寫" tag:SrutiModeDictate];
        [self addSubview:_btnChat];
        [self addSubview:_btnDictate];

        _thumbLeading = [_thumb.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:2.0];
        _thumbWidth = [_thumb.widthAnchor constraintEqualToAnchor:_btnChat.widthAnchor];

        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:24.0],
            [_btnChat.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:2.0],
            [_btnChat.topAnchor constraintEqualToAnchor:self.topAnchor constant:2.0],
            [_btnChat.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-2.0],
            [_btnChat.widthAnchor constraintEqualToConstant:48.0],

            [_btnDictate.leadingAnchor constraintEqualToAnchor:_btnChat.trailingAnchor],
            [_btnDictate.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-2.0],
            [_btnDictate.topAnchor constraintEqualToAnchor:self.topAnchor constant:2.0],
            [_btnDictate.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-2.0],
            [_btnDictate.widthAnchor constraintEqualToConstant:48.0],

            [_thumb.topAnchor constraintEqualToAnchor:self.topAnchor constant:2.0],
            [_thumb.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-2.0],
            _thumbLeading,
            _thumbWidth
        ]];

        _selectedMode = SrutiConfig.shared.mode;
        [self updateSelectionAnimated:NO];
        [self refreshColors];
    }
    return self;
}

- (NSButton *)makeSegment:(NSString *)title tag:(NSInteger)tag {
    NSButton *b = [[NSButton alloc] init];
    b.title = title;
    b.bordered = NO;
    b.tag = tag;
    b.font = [NSFont systemFontOfSize:11.0 weight:NSFontWeightMedium];
    b.target = self;
    b.action = @selector(segmentClicked:);
    b.translatesAutoresizingMaskIntoConstraints = NO;
    return b;
}

- (void)segmentClicked:(NSButton *)sender {
    SrutiMode m = (SrutiMode)sender.tag;
    if (m != _selectedMode) {
        _selectedMode = m;
        [self updateSelectionAnimated:YES];
        if (self.onSelectMode) self.onSelectMode(m);
    }
}

- (void)setSelectedMode:(SrutiMode)selectedMode {
    SrutiMode clamped = (selectedMode == SrutiModeDictate) ? SrutiModeDictate : SrutiModeAssistant;
    if (_selectedMode == clamped) return;
    _selectedMode = clamped;
    [self updateSelectionAnimated:YES];
}

- (void)updateSelectionAnimated:(BOOL)animated {
    CGFloat targetX = (_selectedMode == SrutiModeDictate) ? 50.0 : 2.0;
    if (animated) {
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
            ctx.duration = 0.20;
            ctx.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            self->_thumbLeading.animator.constant = targetX;
        }];
    } else {
        _thumbLeading.constant = targetX;
    }
    [self refreshColors];
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self refreshColors];
}

- (BOOL)mouseDownCanMoveWindow { return NO; }

- (NSAttributedString *)attributedTitle:(NSString *)title selected:(BOOL)selected {
    NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
    ps.alignment = NSTextAlignmentCenter;
    return [[NSAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:11.0 weight:(selected ? NSFontWeightSemibold : NSFontWeightMedium)],
        NSForegroundColorAttributeName: selected ? NSColor.labelColor : NSColor.secondaryLabelColor,
        NSParagraphStyleAttributeName: ps
    }];
}

- (void)refreshColors {
    BOOL dark = SrutiIsDarkAppearance(self.effectiveAppearance);
    self.layer.cornerRadius = 12.0;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 0.5;
    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        self.layer.backgroundColor = (dark ? [NSColor colorWithCalibratedWhite:1.0 alpha:0.08]
                                           : [NSColor colorWithCalibratedWhite:0.0 alpha:0.055]).CGColor;
        self.layer.borderColor = (dark ? [NSColor colorWithCalibratedWhite:1.0 alpha:0.12]
                                       : [NSColor colorWithCalibratedWhite:0.0 alpha:0.08]).CGColor;
        self->_thumb.layer.backgroundColor = (dark ? [NSColor colorWithCalibratedWhite:1.0 alpha:0.20]
                                                   : [NSColor colorWithCalibratedWhite:1.0 alpha:0.92]).CGColor;
        self->_thumb.layer.shadowColor = NSColor.blackColor.CGColor;
        self->_thumb.layer.shadowOpacity = dark ? 0.25f : 0.12f;
        self->_thumb.layer.shadowRadius = 2.0;
        self->_thumb.layer.shadowOffset = CGSizeMake(0, -0.5);
    }];
    _btnChat.attributedTitle = [self attributedTitle:@"對話" selected:(_selectedMode == SrutiModeAssistant)];
    _btnDictate.attributedTitle = [self attributedTitle:@"聽寫" selected:(_selectedMode == SrutiModeDictate)];
}
@end

// MARK: - Live 60fps Apple Acoustic Waveform Visualizer

@interface SrutiWaveformView : NSView
@property (nonatomic, assign) float level;
@property (nonatomic, assign) BOOL active;
@property (nonatomic, assign) BOOL speakingMode;
@end

@implementation SrutiWaveformView {
    float _bars[9];
    float _targetLevel;
    NSTimer *_animTimer;
    double _phase;
}
- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        for (int i = 0; i < 9; i++) _bars[i] = 0.16f;
    }
    return self;
}
- (void)dealloc {
    [_animTimer invalidate];
}
- (void)setLevel:(float)level {
    _level = level;
    _targetLevel = fmaxf(0.14f, fminf(1.0f, level));
}
- (void)setActive:(BOOL)active {
    if (_active == active) return;
    _active = active;
    [self syncTimer];
}
- (void)setSpeakingMode:(BOOL)speakingMode {
    if (_speakingMode == speakingMode) return;
    _speakingMode = speakingMode;
    [self syncTimer];
}
- (void)syncTimer {
    BOOL shouldRun = _active || _speakingMode;
    if (shouldRun && !_animTimer) {
        __weak typeof(self) ws = self;
        _animTimer = [NSTimer scheduledTimerWithTimeInterval:(1.0 / 45.0) repeats:YES block:^(NSTimer *t) {
            (void)t;
            [ws stepAnimation];
        }];
    } else if (!shouldRun && _animTimer) {
        [_animTimer invalidate];
        _animTimer = nil;
        for (int i = 0; i < 9; i++) _bars[i] = 0.16f;
        [self setNeedsDisplay:YES];
    }
}
- (void)stepAnimation {
    _phase += 0.24;
    static const float bell[9] = {0.36f, 0.56f, 0.78f, 0.94f, 1.0f, 0.94f, 0.78f, 0.56f, 0.36f};
    for (int i = 0; i < 9; i++) {
        float wave = 0.5f + 0.5f * sinf((float)_phase + (float)i * 0.85f);
        float base = _active ? _targetLevel : (0.28f + 0.36f * wave);
        float desired = fmaxf(0.16f, fminf(1.0f, (0.22f + 0.78f * base) * bell[i] * (0.72f + 0.28f * wave)));
        _bars[i] += (desired - _bars[i]) * 0.32f;
    }
    [self setNeedsDisplay:YES];
}
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    if (!_active && !_speakingMode) return;
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    int count = 9;
    CGFloat barW = 2.8;
    CGFloat gap = (w - count * barW) / (count - 1);
    NSColor *baseColor = _active ? NSColor.systemRedColor : NSColor.controlAccentColor;
    for (int i = 0; i < count; i++) {
        float amp = _bars[i];
        CGFloat bh = fmaxf(3.2f, (CGFloat)amp * (h - 2.0f));
        CGFloat x = i * (barW + gap);
        CGFloat y = (h - bh) / 2.0;
        NSBezierPath *p = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x, y, barW, bh) xRadius:barW / 2.0 yRadius:barW / 2.0];
        [[baseColor colorWithAlphaComponent:(0.48 + 0.52 * amp)] setFill];
        [p fill];
    }
}
@end

// MARK: - Floating Non-Activating Apple Liquid Glass HUD Panel

@interface SrutiHUDPanel : NSPanel <NSTextFieldDelegate>
@property (nonatomic, copy) void (^onMicToggle)(void);
@property (nonatomic, copy) void (^onModeSelect)(SrutiMode mode);
@property (nonatomic, copy) void (^onSubmitText)(NSString *text);
@property (nonatomic, copy) void (^onStopSpeaking)(void);
@property (nonatomic, copy) void (^onCopy)(void);
@property (nonatomic, copy) void (^onSaveObsidian)(void);
@property (nonatomic, copy) void (^onClear)(void);
@property (nonatomic, copy) void (^onClose)(void);

- (void)presentAnimated;
- (void)dismissAnimated;
- (void)setStatus:(NSString *)text color:(NSColor *)color listening:(BOOL)listening;
- (void)setContextBadge:(NSString *)badge;
- (void)setAudioLevel:(float)level active:(BOOL)active;
- (void)setTranscript:(NSString *)text;
- (void)setResponse:(NSString *)text;
- (void)appendResponse:(NSString *)chunk;
- (void)setSpeaking:(BOOL)speaking;
- (NSString *)currentResponseText;
@end

@implementation SrutiHUDPanel {
    SrutiAdaptiveCardView *_brandBadge;
    NSImageView *_brandIcon;
    SrutiModeSegmentedPill *_modeSegment;
    SrutiAdaptiveCardView *_contextPill;
    NSImageView *_contextIcon;
    NSTextField *_contextLabel;
    SrutiWaveformView *_waveform;
    NSView *_statusDot;
    NSTextField *_statusLabel;
    NSTextField *_shortcutHints;
    NSImageView *_transcriptIcon;
    NSTextField *_transcriptLabel;
    NSTextView *_responseTextView;
    NSTextField *_emptyResponsePlaceholder;
    SrutiAdaptiveCardView *_inputCapsule;
    NSTextField *_inputField;
    NSButton *_sendButton;
    SrutiGlassButton *_micButton;
    SrutiGlassButton *_stopSpeakButton;
    SrutiGlassButton *_copyButton;
    SrutiGlassButton *_obsidianButton;
    SrutiGlassButton *_clearButton;
    NSDictionary *_responseAttributes;
}

- (instancetype)init {
    CGFloat w = 580.0, h = 382.0;
    NSRect sf = NSScreen.mainScreen ? NSScreen.mainScreen.visibleFrame : NSMakeRect(0, 0, 1440, 900);
    NSRect rect = NSMakeRect(NSMidX(sf) - w / 2.0, NSMinY(sf) + 96.0, w, h);
    self = [super initWithContentRect:rect
                            styleMask:(NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskBorderless)
                              backing:NSBackingStoreBuffered
                                defer:NO];
    if (self) {
        self.floatingPanel = YES;
        self.level = NSFloatingWindowLevel;
        self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
        self.movableByWindowBackground = YES;
        self.backgroundColor = NSColor.clearColor;
        self.opaque = NO;
        self.hasShadow = YES;
        self.hidesOnDeactivate = NO;

        NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
        ps.lineSpacing = 4.5;
        ps.paragraphSpacing = 6.0;
        _responseAttributes = @{
            NSFontAttributeName: [NSFont systemFontOfSize:13.5 weight:NSFontWeightRegular],
            NSForegroundColorAttributeName: NSColor.labelColor,
            NSParagraphStyleAttributeName: ps
        };
        [self buildUI];
    }
    return self;
}

- (BOOL)canBecomeKeyWindow { return YES; }

- (void)cancelOperation:(id)sender {
    (void)sender;
    if (self.onClose) self.onClose();
}

- (void)presentAnimated {
    if (self.isVisible && self.alphaValue > 0.95) {
        [self orderFrontRegardless];
        return;
    }
    NSRect target = self.frame;
    NSRect start = NSOffsetRect(target, 0, -10.0);
    self.alphaValue = 0.0;
    [self setFrame:start display:NO];
    [self orderFrontRegardless];
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.22;
        ctx.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.22f :1.0f :0.36f :1.0f];
        self.animator.alphaValue = 1.0;
        [self.animator setFrame:target display:YES];
    }];
}

- (void)dismissAnimated {
    if (!self.isVisible) return;
    NSRect current = self.frame;
    NSRect endRect = NSOffsetRect(current, 0, -8.0);
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.16;
        ctx.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
        self.animator.alphaValue = 0.0;
        [self.animator setFrame:endRect display:YES];
    } completionHandler:^{
        [self orderOut:nil];
        [self setFrame:current display:NO];
        self.alphaValue = 1.0;
    }];
}

- (void)buildUI {
    // Root surface: Genuine macOS 26 Tahoe NSGlassEffectView (adaptive Light & Dark Liquid Glass)
    NSView *glassInner = nil;
    NSView *rootGlass = SrutiCreateGlassView(self.contentView.bounds, 26.0, nil, NO, 0, &glassInner);
    rootGlass.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    self.contentView = rootGlass;

    // 1. Header Bar: Brand Glyph + Śruti + Segmented Mode Pill + Context Pill + Live Waveform + Close
    _brandBadge = [[SrutiAdaptiveCardView alloc] initWithFrame:NSZeroRect];
    _brandBadge.cornerRadius = 8.0;
    _brandBadge.borderWidth = 0.0;
    _brandBadge.fillColor = [NSColor.controlAccentColor colorWithAlphaComponent:0.16];
    _brandBadge.translatesAutoresizingMaskIntoConstraints = NO;

    _brandIcon = [[NSImageView alloc] init];
    _brandIcon.image = SrutiSymbolImage(@"waveform", 12.5, NSFontWeightSemibold);
    _brandIcon.contentTintColor = NSColor.controlAccentColor;
    _brandIcon.translatesAutoresizingMaskIntoConstraints = NO;
    [_brandBadge addSubview:_brandIcon];
    [NSLayoutConstraint activateConstraints:@[
        [_brandBadge.widthAnchor constraintEqualToConstant:24.0],
        [_brandBadge.heightAnchor constraintEqualToConstant:24.0],
        [_brandIcon.centerXAnchor constraintEqualToAnchor:_brandBadge.centerXAnchor],
        [_brandIcon.centerYAnchor constraintEqualToAnchor:_brandBadge.centerYAnchor]
    ]];

    NSTextField *titleLbl = [NSTextField labelWithString:@"Śruti"];
    titleLbl.font = [NSFont systemFontOfSize:14.5 weight:NSFontWeightSemibold];
    titleLbl.textColor = NSColor.labelColor;

    NSTextField *devLbl = [NSTextField labelWithString:@"श्रुति"];
    devLbl.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightRegular];
    devLbl.textColor = NSColor.tertiaryLabelColor;

    _modeSegment = [[SrutiModeSegmentedPill alloc] initWithFrame:NSZeroRect];
    __weak typeof(self) ws = self;
    _modeSegment.onSelectMode = ^(SrutiMode mode) {
        __strong typeof(ws) s = ws;
        if (s && s.onModeSelect) s.onModeSelect(mode);
    };

    _contextPill = [[SrutiAdaptiveCardView alloc] initWithFrame:NSZeroRect];
    _contextPill.cornerRadius = 11.0;
    _contextPill.translatesAutoresizingMaskIntoConstraints = NO;
    _contextPill.hidden = YES;

    _contextIcon = [[NSImageView alloc] init];
    _contextIcon.image = SrutiSymbolImage(@"macwindow", 10.0, NSFontWeightMedium);
    _contextIcon.contentTintColor = NSColor.secondaryLabelColor;
    _contextIcon.translatesAutoresizingMaskIntoConstraints = NO;

    _contextLabel = [NSTextField labelWithString:@""];
    _contextLabel.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightMedium];
    _contextLabel.textColor = NSColor.secondaryLabelColor;
    _contextLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    NSStackView *ctxStack = [NSStackView stackViewWithViews:@[_contextIcon, _contextLabel]];
    ctxStack.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    ctxStack.alignment = NSLayoutAttributeCenterY;
    ctxStack.spacing = 4.0;
    ctxStack.translatesAutoresizingMaskIntoConstraints = NO;
    [_contextPill addSubview:ctxStack];
    [NSLayoutConstraint activateConstraints:@[
        [_contextPill.heightAnchor constraintEqualToConstant:22.0],
        [ctxStack.leadingAnchor constraintEqualToAnchor:_contextPill.leadingAnchor constant:8.0],
        [ctxStack.trailingAnchor constraintEqualToAnchor:_contextPill.trailingAnchor constant:-8.0],
        [ctxStack.centerYAnchor constraintEqualToAnchor:_contextPill.centerYAnchor],
        [_contextPill.widthAnchor constraintLessThanOrEqualToConstant:155.0]
    ]];

    _waveform = [[SrutiWaveformView alloc] initWithFrame:NSMakeRect(0, 0, 48, 18)];
    _waveform.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [_waveform.widthAnchor constraintEqualToConstant:48.0],
        [_waveform.heightAnchor constraintEqualToConstant:18.0]
    ]];

    SrutiGlassButton *closeBtn = [[SrutiGlassButton alloc] initWithTitle:nil subtitle:nil symbolName:@"xmark" height:24.0 prominent:NO circular:YES];
    closeBtn.foregroundColor = NSColor.secondaryLabelColor;
    closeBtn.toolTip = @"隱藏浮動視窗 (Esc)";
    closeBtn.onClick = ^{ [ws handleClose]; };

    NSView *headerSpacer = [[NSView alloc] init];
    [headerSpacer setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *header = [NSStackView stackViewWithViews:@[_brandBadge, titleLbl, devLbl, _modeSegment, _contextPill, headerSpacer, _waveform, closeBtn]];
    header.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    header.alignment = NSLayoutAttributeCenterY;
    header.spacing = 7.0;
    header.translatesAutoresizingMaskIntoConstraints = NO;

    // 2. Status Row: Breathing Status Indicator + Crisp Secondary Label + Keycap Hints
    _statusDot = [[NSView alloc] init];
    _statusDot.wantsLayer = YES;
    _statusDot.layer.cornerRadius = 3.5;
    _statusDot.layer.backgroundColor = NSColor.systemGreenColor.CGColor;
    _statusDot.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [_statusDot.widthAnchor constraintEqualToConstant:7.0],
        [_statusDot.heightAnchor constraintEqualToConstant:7.0]
    ]];

    _statusLabel = [NSTextField labelWithString:@"就緒 · 本機離線 Gemma 4"];
    _statusLabel.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium];
    _statusLabel.textColor = NSColor.secondaryLabelColor;
    _statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [_statusLabel setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

    _shortcutHints = [NSTextField labelWithString:@"⌥Space 對話 · ⌥⇧Space 聽寫 · ⌥E 改寫"];
    _shortcutHints.font = [NSFont monospacedDigitSystemFontOfSize:10.5 weight:NSFontWeightRegular];
    _shortcutHints.textColor = NSColor.tertiaryLabelColor;
    [_shortcutHints setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSView *statusSpacer = [[NSView alloc] init];
    [statusSpacer setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *statusRow = [NSStackView stackViewWithViews:@[_statusDot, _statusLabel, statusSpacer, _shortcutHints]];
    statusRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    statusRow.alignment = NSLayoutAttributeCenterY;
    statusRow.spacing = 6.0;
    statusRow.translatesAutoresizingMaskIntoConstraints = NO;

    // 3. Spoken Transcript Card (Concentric 14pt Adaptive Surface)
    SrutiAdaptiveCardView *transcriptBox = [[SrutiAdaptiveCardView alloc] initWithFrame:NSZeroRect];
    transcriptBox.cornerRadius = 14.0;
    transcriptBox.translatesAutoresizingMaskIntoConstraints = NO;

    _transcriptIcon = [[NSImageView alloc] init];
    _transcriptIcon.image = SrutiSymbolImage(@"quote.opening", 11.0, NSFontWeightMedium);
    _transcriptIcon.contentTintColor = NSColor.tertiaryLabelColor;
    _transcriptIcon.translatesAutoresizingMaskIntoConstraints = NO;

    _transcriptLabel = [NSTextField wrappingLabelWithString:@""];
    _transcriptLabel.font = [NSFont systemFontOfSize:13.0 weight:NSFontWeightMedium];
    _transcriptLabel.textColor = NSColor.labelColor;
    _transcriptLabel.maximumNumberOfLines = 3;
    _transcriptLabel.placeholderString = @"按下 ⌥Space 開始說話、⌥⇧Space 聽寫潤飾，或選取文字按 ⌥E…";
    _transcriptLabel.translatesAutoresizingMaskIntoConstraints = NO;

    [transcriptBox addSubview:_transcriptIcon];
    [transcriptBox addSubview:_transcriptLabel];
    [NSLayoutConstraint activateConstraints:@[
        [_transcriptIcon.leadingAnchor constraintEqualToAnchor:transcriptBox.leadingAnchor constant:12.0],
        [_transcriptIcon.topAnchor constraintEqualToAnchor:transcriptBox.topAnchor constant:11.0],
        [_transcriptIcon.widthAnchor constraintEqualToConstant:14.0],
        [_transcriptLabel.topAnchor constraintEqualToAnchor:transcriptBox.topAnchor constant:9.0],
        [_transcriptLabel.bottomAnchor constraintEqualToAnchor:transcriptBox.bottomAnchor constant:-9.0],
        [_transcriptLabel.leadingAnchor constraintEqualToAnchor:_transcriptIcon.trailingAnchor constant:7.0],
        [_transcriptLabel.trailingAnchor constraintEqualToAnchor:transcriptBox.trailingAnchor constant:-12.0],
        [transcriptBox.heightAnchor constraintGreaterThanOrEqualToConstant:38.0]
    ]];

    // 4. Response Reading Surface (Concentric 16pt Legible Reading Plane inside Liquid Glass)
    SrutiAdaptiveCardView *responseCard = [[SrutiAdaptiveCardView alloc] initWithFrame:NSZeroRect];
    responseCard.cornerRadius = 16.0;
    responseCard.fillColor = SrutiDynamicColor(^NSColor *(BOOL isDark) {
        return isDark ? [NSColor colorWithCalibratedWhite:0.0 alpha:0.18]
                      : [NSColor colorWithCalibratedWhite:1.0 alpha:0.46];
    });
    responseCard.translatesAutoresizingMaskIntoConstraints = NO;

    NSScrollView *scroll = [[NSScrollView alloc] init];
    scroll.hasVerticalScroller = YES;
    scroll.scrollerStyle = NSScrollerStyleOverlay;
    scroll.drawsBackground = NO;
    scroll.borderType = NSNoBorder;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;

    _responseTextView = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 520, 140)];
    _responseTextView.editable = NO;
    _responseTextView.selectable = YES;
    _responseTextView.drawsBackground = NO;
    _responseTextView.textColor = NSColor.labelColor;
    _responseTextView.font = [NSFont systemFontOfSize:13.5 weight:NSFontWeightRegular];
    _responseTextView.textContainerInset = NSMakeSize(10, 10);
    _responseTextView.autoresizingMask = NSViewWidthSizable;
    scroll.documentView = _responseTextView;

    _emptyResponsePlaceholder = [NSTextField labelWithString:@"回覆與潤飾結果會即時串流顯示於此"];
    _emptyResponsePlaceholder.font = [NSFont systemFontOfSize:12.5 weight:NSFontWeightRegular];
    _emptyResponsePlaceholder.textColor = NSColor.tertiaryLabelColor;
    _emptyResponsePlaceholder.translatesAutoresizingMaskIntoConstraints = NO;

    [responseCard addSubview:scroll];
    [responseCard addSubview:_emptyResponsePlaceholder];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:responseCard.topAnchor constant:2.0],
        [scroll.bottomAnchor constraintEqualToAnchor:responseCard.bottomAnchor constant:-2.0],
        [scroll.leadingAnchor constraintEqualToAnchor:responseCard.leadingAnchor constant:2.0],
        [scroll.trailingAnchor constraintEqualToAnchor:responseCard.trailingAnchor constant:-2.0],
        [_emptyResponsePlaceholder.centerXAnchor constraintEqualToAnchor:responseCard.centerXAnchor],
        [_emptyResponsePlaceholder.centerYAnchor constraintEqualToAnchor:responseCard.centerYAnchor],
        [responseCard.heightAnchor constraintGreaterThanOrEqualToConstant:132.0]
    ]];

    // 5. Spotlight-Style Liquid Capsule Input Field
    _inputCapsule = [[SrutiAdaptiveCardView alloc] initWithFrame:NSZeroRect];
    _inputCapsule.cornerRadius = 18.0;
    _inputCapsule.borderWidth = 0.75;
    _inputCapsule.fillColor = SrutiDynamicColor(^NSColor *(BOOL isDark) {
        return isDark ? [NSColor colorWithCalibratedWhite:1.0 alpha:0.08]
                      : [NSColor colorWithCalibratedWhite:1.0 alpha:0.62];
    });
    _inputCapsule.translatesAutoresizingMaskIntoConstraints = NO;

    NSImageView *promptIcon = [[NSImageView alloc] init];
    promptIcon.image = SrutiSymbolImage(@"sparkles", 13.0, NSFontWeightMedium);
    promptIcon.contentTintColor = NSColor.tertiaryLabelColor;
    promptIcon.translatesAutoresizingMaskIntoConstraints = NO;

    _inputField = [[NSTextField alloc] init];
    _inputField.placeholderString = @"輸入文字或語音指令（例如「翻成德文」「看截圖」「存筆記」）…";
    _inputField.font = [NSFont systemFontOfSize:13.0 weight:NSFontWeightRegular];
    _inputField.textColor = NSColor.labelColor;
    _inputField.drawsBackground = NO;
    _inputField.bordered = NO;
    _inputField.focusRingType = NSFocusRingTypeNone;
    _inputField.delegate = self;
    _inputField.translatesAutoresizingMaskIntoConstraints = NO;

    _sendButton = [[NSButton alloc] init];
    _sendButton.bordered = NO;
    _sendButton.image = SrutiSymbolImage(@"arrow.up.circle.fill", 20.0, NSFontWeightMedium);
    _sendButton.contentTintColor = NSColor.tertiaryLabelColor;
    _sendButton.target = self;
    _sendButton.action = @selector(handleSendInput);
    _sendButton.toolTip = @"送出 (Return)";
    _sendButton.translatesAutoresizingMaskIntoConstraints = NO;

    [_inputCapsule addSubview:promptIcon];
    [_inputCapsule addSubview:_inputField];
    [_inputCapsule addSubview:_sendButton];
    [NSLayoutConstraint activateConstraints:@[
        [_inputCapsule.heightAnchor constraintEqualToConstant:36.0],
        [promptIcon.leadingAnchor constraintEqualToAnchor:_inputCapsule.leadingAnchor constant:12.0],
        [promptIcon.centerYAnchor constraintEqualToAnchor:_inputCapsule.centerYAnchor],
        [promptIcon.widthAnchor constraintEqualToConstant:16.0],
        [_inputField.leadingAnchor constraintEqualToAnchor:promptIcon.trailingAnchor constant:7.0],
        [_inputField.trailingAnchor constraintEqualToAnchor:_sendButton.leadingAnchor constant:-6.0],
        [_inputField.centerYAnchor constraintEqualToAnchor:_inputCapsule.centerYAnchor],
        [_sendButton.trailingAnchor constraintEqualToAnchor:_inputCapsule.trailingAnchor constant:-7.0],
        [_sendButton.centerYAnchor constraintEqualToAnchor:_inputCapsule.centerYAnchor],
        [_sendButton.widthAnchor constraintEqualToConstant:24.0],
        [_sendButton.heightAnchor constraintEqualToConstant:24.0]
    ]];

    // 6. Floating Liquid Glass Toolbar (Wrapped in NSGlassEffectContainerView for native optical merging)
    NSView *toolbarInner = nil;
    NSView *toolbarContainer = SrutiCreateGlassContainer(NSZeroRect, 8.0, &toolbarInner);
    toolbarContainer.translatesAutoresizingMaskIntoConstraints = NO;

    _micButton = [[SrutiGlassButton alloc] initWithTitle:@"說話" subtitle:@"⌥Space" symbolName:@"mic.fill" height:30.0 prominent:YES circular:NO];
    _micButton.onClick = ^{ [ws handleMic]; };

    _stopSpeakButton = [[SrutiGlassButton alloc] initWithTitle:@"靜音" subtitle:nil symbolName:@"speaker.slash.fill" height:30.0 prominent:YES circular:NO];
    _stopSpeakButton.glassTint = [NSColor.systemOrangeColor colorWithAlphaComponent:0.88];
    _stopSpeakButton.hidden = YES;
    _stopSpeakButton.onClick = ^{ [ws handleStopSpeak]; };

    _copyButton = [[SrutiGlassButton alloc] initWithTitle:@"複製" subtitle:nil symbolName:@"doc.on.doc" height:30.0 prominent:NO circular:NO];
    _copyButton.onClick = ^{ [ws handleCopy]; };

    _obsidianButton = [[SrutiGlassButton alloc] initWithTitle:@"存筆記" subtitle:nil symbolName:@"tray.and.arrow.down" height:30.0 prominent:NO circular:NO];
    _obsidianButton.toolTip = @"儲存到 Obsidian Inbox";
    _obsidianButton.onClick = ^{ [ws handleSaveObsidian]; };

    _clearButton = [[SrutiGlassButton alloc] initWithTitle:nil subtitle:nil symbolName:@"trash" height:30.0 prominent:NO circular:YES];
    _clearButton.foregroundColor = NSColor.secondaryLabelColor;
    _clearButton.toolTip = @"清空目前對話";
    _clearButton.onClick = ^{ [ws handleClear]; };

    NSView *toolbarSpacer = [[NSView alloc] init];
    [toolbarSpacer setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *toolbar = [NSStackView stackViewWithViews:@[_micButton, _stopSpeakButton, toolbarSpacer, _copyButton, _obsidianButton, _clearButton]];
    toolbar.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    toolbar.alignment = NSLayoutAttributeCenterY;
    toolbar.spacing = 7.0;
    toolbar.translatesAutoresizingMaskIntoConstraints = NO;
    [toolbarInner addSubview:toolbar];
    [NSLayoutConstraint activateConstraints:@[
        [toolbar.topAnchor constraintEqualToAnchor:toolbarInner.topAnchor],
        [toolbar.bottomAnchor constraintEqualToAnchor:toolbarInner.bottomAnchor],
        [toolbar.leadingAnchor constraintEqualToAnchor:toolbarInner.leadingAnchor],
        [toolbar.trailingAnchor constraintEqualToAnchor:toolbarInner.trailingAnchor],
        [toolbarContainer.heightAnchor constraintEqualToConstant:30.0]
    ]];

    // Master Vertical Stack
    NSStackView *root = [NSStackView stackViewWithViews:@[header, statusRow, transcriptBox, responseCard, _inputCapsule, toolbarContainer]];
    root.orientation = NSUserInterfaceLayoutOrientationVertical;
    root.alignment = NSLayoutAttributeLeading;
    root.spacing = 10.0;
    root.translatesAutoresizingMaskIntoConstraints = NO;
    [glassInner addSubview:root];

    [NSLayoutConstraint activateConstraints:@[
        [root.topAnchor constraintEqualToAnchor:glassInner.topAnchor constant:16.0],
        [root.bottomAnchor constraintEqualToAnchor:glassInner.bottomAnchor constant:-15.0],
        [root.leadingAnchor constraintEqualToAnchor:glassInner.leadingAnchor constant:16.0],
        [root.trailingAnchor constraintEqualToAnchor:glassInner.trailingAnchor constant:-16.0],
        [header.widthAnchor constraintEqualToAnchor:root.widthAnchor],
        [statusRow.widthAnchor constraintEqualToAnchor:root.widthAnchor],
        [transcriptBox.widthAnchor constraintEqualToAnchor:root.widthAnchor],
        [responseCard.widthAnchor constraintEqualToAnchor:root.widthAnchor],
        [_inputCapsule.widthAnchor constraintEqualToAnchor:root.widthAnchor],
        [toolbarContainer.widthAnchor constraintEqualToAnchor:root.widthAnchor]
    ]];
}

- (void)updateDotBreathing:(BOOL)pulse color:(NSColor *)color {
    [_statusDot.layer removeAnimationForKey:@"sruti.pulse"];
    _statusDot.layer.backgroundColor = color.CGColor;
    _statusDot.layer.shadowColor = color.CGColor;
    _statusDot.layer.shadowRadius = pulse ? 4.5 : 0.0;
    _statusDot.layer.shadowOpacity = pulse ? 0.75f : 0.0f;
    _statusDot.layer.shadowOffset = CGSizeZero;
    if (pulse) {
        CABasicAnimation *anim = [CABasicAnimation animationWithKeyPath:@"opacity"];
        anim.fromValue = @1.0;
        anim.toValue = @0.35;
        anim.duration = 0.75;
        anim.autoreverses = YES;
        anim.repeatCount = HUGE_VALF;
        anim.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [_statusDot.layer addAnimation:anim forKey:@"sruti.pulse"];
    }
}

- (void)setStatus:(NSString *)text color:(NSColor *)color listening:(BOOL)listening {
    _statusLabel.stringValue = text ?: @"";
    BOOL busy = listening || [color isEqual:NSColor.systemOrangeColor];
    [self updateDotBreathing:busy color:color];
    _shortcutHints.hidden = (text.length > 22);

    _modeSegment.selectedMode = SrutiConfig.shared.mode;
    _brandIcon.contentTintColor = listening ? NSColor.systemRedColor : NSColor.controlAccentColor;
    _brandBadge.fillColor = [(listening ? NSColor.systemRedColor : NSColor.controlAccentColor) colorWithAlphaComponent:0.16];

    _micButton.title = listening ? @"停止" : @"說話";
    _micButton.symbolName = listening ? @"stop.fill" : @"mic.fill";
    _micButton.glassTint = listening
        ? [NSColor.systemRedColor colorWithAlphaComponent:0.90]
        : [NSColor.controlAccentColor colorWithAlphaComponent:0.86];

    _transcriptIcon.image = SrutiSymbolImage(listening ? @"mic.fill" : @"quote.opening", 11.0, NSFontWeightMedium);
    _transcriptIcon.contentTintColor = listening ? NSColor.systemRedColor : NSColor.tertiaryLabelColor;
    _waveform.active = listening;
}

- (void)setContextBadge:(NSString *)badge {
    if (badge.length > 0) {
        _contextLabel.stringValue = badge;
        NSString *sym = @"macwindow";
        if ([badge containsString:@"郵件"]) sym = @"envelope";
        else if ([badge containsString:@"聊天"]) sym = @"bubble.left";
        else if ([badge containsString:@"開發"]) sym = @"chevron.left.forwardslash.chevron.right";
        else if ([badge containsString:@"學術"]) sym = @"book.closed";
        else if ([badge containsString:@"改寫"]) sym = @"wand.and.stars";
        else if ([badge containsString:@"採樣"]) sym = @"waveform";
        _contextIcon.image = SrutiSymbolImage(sym, 10.0, NSFontWeightMedium);
        _contextPill.hidden = NO;
    } else {
        _contextPill.hidden = YES;
    }
}

- (void)setAudioLevel:(float)level active:(BOOL)active {
    _waveform.active = active;
    _waveform.level = level;
}

- (void)setTranscript:(NSString *)text {
    NSString *clean = text ?: @"";
    if ([clean hasPrefix:@"🎙 "]) clean = [clean substringFromIndex:@"🎙 ".length];
    _transcriptLabel.stringValue = clean;
}

- (void)setResponse:(NSString *)text {
    NSString *val = text ?: @"";
    _emptyResponsePlaceholder.hidden = (val.length > 0);
    NSAttributedString *attr = [[NSAttributedString alloc] initWithString:val attributes:_responseAttributes];
    [_responseTextView.textStorage setAttributedString:attr];
    [_responseTextView scrollToEndOfDocument:nil];
}

- (void)appendResponse:(NSString *)chunk {
    if (chunk.length == 0) return;
    _emptyResponsePlaceholder.hidden = YES;
    NSAttributedString *attr = [[NSAttributedString alloc] initWithString:chunk attributes:_responseAttributes];
    [_responseTextView.textStorage appendAttributedString:attr];
    [_responseTextView scrollToEndOfDocument:nil];
}

- (void)setSpeaking:(BOOL)speaking {
    _stopSpeakButton.hidden = !speaking;
    _waveform.speakingMode = speaking;
}

- (NSString *)currentResponseText { return _responseTextView.string ?: @""; }

- (void)controlTextDidChange:(NSNotification *)obj {
    (void)obj;
    BOOL hasText = [_inputField.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length > 0;
    _sendButton.contentTintColor = hasText ? NSColor.controlAccentColor : NSColor.tertiaryLabelColor;
}

- (void)controlTextDidBeginEditing:(NSNotification *)obj {
    (void)obj;
    _inputCapsule.strokeColor = [NSColor.controlAccentColor colorWithAlphaComponent:0.55];
    _inputCapsule.borderWidth = 1.25;
}

- (void)controlTextDidEndEditing:(NSNotification *)obj {
    (void)obj;
    _inputCapsule.strokeColor = SrutiDynamicColor(^NSColor *(BOOL isDark) {
        return isDark ? [NSColor colorWithCalibratedWhite:1.0 alpha:0.12]
                      : [NSColor colorWithCalibratedWhite:0.0 alpha:0.08];
    });
    _inputCapsule.borderWidth = 0.75;
}

- (void)handleSendInput {
    NSString *txt = [_inputField.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (txt.length > 0) {
        _inputField.stringValue = @"";
        _sendButton.contentTintColor = NSColor.tertiaryLabelColor;
        if (self.onSubmitText) self.onSubmitText(txt);
    }
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)commandSelector {
    (void)control; (void)textView;
    if (commandSelector == @selector(insertNewline:)) {
        [self handleSendInput];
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
- (void)handleCopy {
    if (self.currentResponseText.length > 0) {
        [_copyButton flashConfirmationWithSymbol:@"checkmark" title:@"已複製"];
    }
    if (self.onCopy) self.onCopy();
}
- (void)handleSaveObsidian {
    if (self.currentResponseText.length > 0) {
        [_obsidianButton flashConfirmationWithSymbol:@"checkmark" title:@"已儲存"];
    }
    if (self.onSaveObsidian) self.onSaveObsidian();
}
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
    SrutiWakeWordController *_wakeWord;
    SrutiOllamaClient *_ollama;
    SrutiSpeaker *_speaker;
    SrutiHUDPanel *_hud;
    NSMutableArray<NSDictionary *> *_history;
    BOOL _ollamaHealthy;
    BOOL _voiceServerHealthy;
    BOOL _isSpeaking;
    BOOL _isHandlingWakeGreeting;
    BOOL _isProcessingLLM;
    NSTimer *_wakeResumeTimer;
    NSString *_voiceServerEngine;
    NSNumber *_activeOneShotMode;
    SrutiAppContext *_capturedAppContext;
    NSString *_capturedSelection;
}

- (NSString *)systemPrompt {
    return @"你是 Śruti（श्रुति），運行在使用者本機 Mac 上的離線語音助手，由 Google Gemma 4 驅動。\n"
           @"重要背景：使用者是「開口說話」跟你對話的。Śruti 已用 Apple 本機語音辨識把使用者的語音即時轉成文字交給你，"
           @"你的回覆也會由 Śruti 用語音朗讀出來（可能是使用者自己的 Apple 個人聲音）。"
           @"因此你「能聽見」也「能說話」，絕不要說自己只能處理文字、聽不到聲音或無法語音互動。\n"
           @"原則：\n"
           @"1. 預設使用簡潔、自然、曉暢的現代繁體中文回覆（保留學術專有名詞，避免假古董文言腔）；若使用者要求使用英文、德文或中英德混合表達，請自然配合輸出對應語言。\n"
           @"2. 回覆會被朗讀：先講結論，口語自然，通常 1～4 句即可；不要使用 Markdown 粗體、標題或表格符號，除非使用者要求程式碼或清單。\n"
           @"3. 絕不捏造文獻、頁碼或事實。";
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    [SrutiPersonalStore shared]; // Ensure ~/.config/sruti/dictionary.json exists

    _hotKeys = [[SrutiHotKeyManager alloc] init];
    _speech = [[SrutiSpeechController alloc] init];
    _wakeWord = [[SrutiWakeWordController alloc] init];
    _ollama = [[SrutiOllamaClient alloc] init];
    _speaker = [[SrutiSpeaker alloc] init];
    _hud = [[SrutiHUDPanel alloc] init];
    _history = [NSMutableArray array];

    _statusItem = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    [self updateStatusIconListening:NO];
    [self rebuildMenu];
    [self wireCallbacks];
    [_hotKeys registerHotKeys];
    [self refreshHealth];
    if ([NSProcessInfo.processInfo.environment[@"SRUTI_SHOW_HUD"] isEqualToString:@"1"]) {
        [_hud presentAnimated];
    }
    if (SrutiConfig.shared.wakeWordEnabled) {
        [_speaker prewarmWakeGreeting];
        [self ensureWakeWordPermissionsAndStart:NO];
    }

    // Rebuild the voice menu when personal/system voices become available
    __weak typeof(self) wsv = self;
    [NSNotificationCenter.defaultCenter addObserverForName:AVSpeechSynthesisAvailableVoicesDidChangeNotification
                                                    object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *n) { (void)n; [wsv rebuildMenu]; }];
    // Ad-hoc rebuilt apps may lose their Personal Voice grant: re-request quietly if a personal voice is selected
    if (@available(macOS 14.0, *)) {
        if ([SrutiConfig.shared.voiceIdentifier containsString:@"personalvoice"] &&
            AVSpeechSynthesizer.personalVoiceAuthorizationStatus != AVSpeechSynthesisPersonalVoiceAuthorizationStatusAuthorized) {
            [AVSpeechSynthesizer requestPersonalVoiceAuthorizationWithCompletionHandler:^(AVSpeechSynthesisPersonalVoiceAuthorizationStatus status) {
                (void)status;
                dispatch_async(dispatch_get_main_queue(), ^{ [wsv rebuildMenu]; });
            }];
        }
    }
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    (void)sender; (void)flag;
    [_hud presentAnimated];
    [self rebuildMenu];
    return YES;
}

- (void)updateStatusIconListening:(BOOL)listening {
    NSStatusBarButton *btn = _statusItem.button;
    if (!btn) return;
    BOOL wakeOn = SrutiConfig.shared.wakeWordEnabled;
    NSString *sym = listening ? @"waveform.circle.fill" : (wakeOn ? @"waveform.badge.mic" : @"waveform");
    NSImage *img = SrutiSymbolImage(sym, 14.0, listening ? NSFontWeightSemibold : NSFontWeightMedium)
                ?: SrutiSymbolImage(@"waveform", 14.0, NSFontWeightMedium);
    img.template = !listening;
    btn.image = img;
    btn.title = listening ? @" 聆聽中" : @" Śruti";
    btn.toolTip = wakeOn
        ? [NSString stringWithFormat:@"Śruti · 待命喚醒中（直接說「%@」）", SrutiConfig.shared.wakeWordPhrase]
        : @"Śruti · 本機離線語音副駕 (⌥Space)";
    btn.contentTintColor = listening ? NSColor.systemRedColor : nil;
}

- (void)syncWakeWordState {
    [_wakeResumeTimer invalidate];
    _wakeResumeTimer = nil;

    SrutiConfig *cfg = SrutiConfig.shared;
    if (!cfg.wakeWordEnabled) {
        [_wakeWord stop];
        [self updateStatusIconListening:_speech.isListening];
        return;
    }

    if (_speech.isListening || _speech.isRecordingSample || _isSpeaking || _isHandlingWakeGreeting || _isProcessingLLM) {
        [_wakeWord stop];
        return;
    }

    __weak typeof(self) ws = self;
    _wakeResumeTimer = [NSTimer scheduledTimerWithTimeInterval:0.65 repeats:NO block:^(NSTimer *t) {
        (void)t;
        __strong typeof(ws) s = ws;
        if (!s || !SrutiConfig.shared.wakeWordEnabled) return;
        if (s->_speech.isListening || s->_speech.isRecordingSample || s->_isSpeaking || s->_isHandlingWakeGreeting || s->_isProcessingLLM) return;
        s->_wakeWord.wakePhrase = SrutiConfig.shared.wakeWordPhrase;
        s->_wakeWord.localeIdentifier = SrutiConfig.shared.localeIdentifier;
        [s->_wakeWord start];
        [s updateStatusIconListening:NO];
    }];
}

- (void)ensureWakeWordPermissionsAndStart:(BOOL)showAlertOnDeny {
    __weak typeof(self) ws = self;
    [_speech requestPermissions:^(BOOL granted, NSString *errMsg) {
        __strong typeof(ws) s = ws;
        if (!s) return;
        if (!granted) {
            SrutiConfig.shared.wakeWordEnabled = NO;
            [s rebuildMenu];
            [s updateStatusIconListening:NO];
            if (showAlertOnDeny) {
                [s showAlert:@"開啟「Hi Śruti」語音喚醒需要權限" message:(errMsg ?: @"請在系統設定開啟麥克風與語音辨識權限。")];
            }
            return;
        }
        [s updateStatusIconListening:NO];
        [s rebuildMenu];
        [s->_hud setStatus:[NSString stringWithFormat:@"待命喚醒中 · 直接說「%@」", SrutiConfig.shared.wakeWordPhrase]
                     color:NSColor.controlAccentColor listening:NO];
        [s syncWakeWordState];
    }];
}

- (void)handleWakeWordTriggeredWithTrailing:(NSString *)trailingCommand {
    SrutiAppContext *ctx = [SrutiAppContext captureFrontmostExcludingSelf];
    if (ctx) _capturedAppContext = ctx;

    [_hud presentAnimated];
    if (_capturedAppContext) [_hud setContextBadge:_capturedAppContext.displayLabel];
    [[NSSound soundNamed:@"Glass"] play];

    NSString *cmd = [trailingCommand stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (cmd.length >= 2) {
        [_hud setTranscript:[NSString stringWithFormat:@"「%@」", cmd]];
        [self handleUtterance:cmd mode:SrutiConfig.shared.mode];
        return;
    }

    _isHandlingWakeGreeting = YES;
    [_hud setTranscript:[NSString stringWithFormat:@"「%@」", SrutiConfig.shared.wakeWordPhrase]];
    [_hud setStatus:@"我在，請問要做什麼？" color:NSColor.controlAccentColor listening:NO];

    __weak typeof(self) ws = self;
    if (SrutiConfig.shared.wakeGreetingEnabled) {
        [_speaker playWakeGreetingWithCompletion:^{
            __strong typeof(ws) s = ws;
            if (!s) return;
            s->_isHandlingWakeGreeting = NO;
            [s toggleListeningWithOverride:@(SrutiModeAssistant)];
        }];
    } else {
        _isHandlingWakeGreeting = NO;
        [self toggleListeningWithOverride:@(SrutiModeAssistant)];
    }
}

- (NSMenuItem *)makeSectionHeader:(NSString *)title {
    if (@available(macOS 14.0, *)) {
        return [NSMenuItem sectionHeaderWithTitle:title];
    }
    NSMenuItem *hdr = [[NSMenuItem alloc] initWithTitle:title action:nil keyEquivalent:@""];
    hdr.enabled = NO;
    return hdr;
}

- (void)applySymbol:(NSString *)symbol tint:(nullable NSColor *)tint toMenuItem:(NSMenuItem *)item {
    NSImage *img = SrutiSymbolImage(symbol, 13.0, NSFontWeightRegular);
    if (!img) return;
    if (tint) {
        NSImageSymbolConfiguration *colorCfg = [NSImageSymbolConfiguration configurationWithHierarchicalColor:tint];
        img = [img imageWithSymbolConfiguration:colorCfg] ?: img;
        img.template = NO;
    } else {
        img.template = YES;
    }
    item.image = img;
}

- (NSString *)currentVoiceLabel {
    SrutiConfig *cfg = SrutiConfig.shared;
    if (cfg.edgeVoiceName.length > 0 && cfg.edgeTTSBinaryPath.length > 0) {
        return @"曉曉 · Sonia · Seraphina";
    }
    return @"離線系統語音";
}

- (void)rebuildMenu {
    NSMenu *menu = [[NSMenu alloc] init];
    SrutiConfig *cfg = SrutiConfig.shared;

    [menu addItem:[self makeSectionHeader:@"Śruti · 本機離線語音副駕"]];

    NSString *hTitle = _ollamaHealthy
        ? [NSString stringWithFormat:@"本機模型已就緒：%@", cfg.modelName]
        : @"未偵測到 Ollama（點此重新檢測）";
    NSMenuItem *health = [[NSMenuItem alloc] initWithTitle:hTitle action:@selector(menuRefreshHealth) keyEquivalent:@""];
    health.target = self;
    [self applySymbol:(_ollamaHealthy ? @"checkmark.circle.fill" : @"exclamationmark.triangle.fill")
                 tint:(_ollamaHealthy ? NSColor.systemGreenColor : NSColor.systemOrangeColor)
           toMenuItem:health];
    [menu addItem:health];
    [menu addItem:[NSMenuItem separatorItem]];

    // Primary Actions
    NSMenuItem *listen = [[NSMenuItem alloc] initWithTitle:(_speech.isListening ? @"停止聆聽（⌥ Space）" : @"開始語音對話／指令（⌥ Space）")
                                                    action:@selector(menuToggleListen) keyEquivalent:@""];
    listen.target = self;
    [self applySymbol:(_speech.isListening ? @"stop.circle.fill" : @"mic.fill")
                 tint:(_speech.isListening ? NSColor.systemRedColor : nil)
           toMenuItem:listen];
    [menu addItem:listen];

    NSMenuItem *dictate = [[NSMenuItem alloc] initWithTitle:@"Typeless 情境聽寫潤飾（⌥⇧ Space）"
                                                     action:@selector(menuTriggerDictate) keyEquivalent:@""];
    dictate.target = self;
    [self applySymbol:@"waveform.and.mic" tint:nil toMenuItem:dictate];
    [menu addItem:dictate];

    NSMenuItem *speakEdit = [[NSMenuItem alloc] initWithTitle:@"選中文字語音改寫（⌥ E）"
                                                       action:@selector(menuTriggerSpeakEdit) keyEquivalent:@""];
    speakEdit.target = self;
    [self applySymbol:@"wand.and.stars" tint:nil toMenuItem:speakEdit];
    [menu addItem:speakEdit];

    NSMenuItem *hudItem = [[NSMenuItem alloc] initWithTitle:(_hud.isVisible ? @"隱藏浮動視窗（⌥⌘ Space）" : @"顯示浮動視窗（⌥⌘ Space）")
                                                     action:@selector(menuToggleHUD) keyEquivalent:@""];
    hudItem.target = self;
    [self applySymbol:@"macwindow" tint:nil toMenuItem:hudItem];
    [menu addItem:hudItem];

    // Hands-Free Wake Word ("Hi Śruti") Submenu
    NSMenu *wakeMenu = [[NSMenu alloc] init];
    NSMenuItem *wakeToggle = [[NSMenuItem alloc] initWithTitle:(cfg.wakeWordEnabled ? @"已開啟免鍵盤語音喚醒" : @"開啟免鍵盤語音喚醒")
                                                        action:@selector(menuToggleWakeWord) keyEquivalent:@""];
    wakeToggle.target = self;
    wakeToggle.state = cfg.wakeWordEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    [self applySymbol:(cfg.wakeWordEnabled ? @"checkmark.circle.fill" : @"mic.badge.plus")
                 tint:(cfg.wakeWordEnabled ? NSColor.controlAccentColor : nil)
           toMenuItem:wakeToggle];
    [wakeMenu addItem:wakeToggle];

    NSMenuItem *greetToggle = [[NSMenuItem alloc] initWithTitle:@"喚醒後語音詢問「我在，請問要做什麼？」"
                                                         action:@selector(menuToggleWakeGreeting) keyEquivalent:@""];
    greetToggle.target = self;
    greetToggle.state = cfg.wakeGreetingEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    [self applySymbol:@"bubble.left.and.text.bubble.right" tint:nil toMenuItem:greetToggle];
    [wakeMenu addItem:greetToggle];

    [wakeMenu addItem:[NSMenuItem separatorItem]];
    [wakeMenu addItem:[self makeSectionHeader:@"喚醒詞設定"]];
    for (NSString *preset in @[@"Hi Śruti", @"Hey Śruti", @"嗨 Śruti"]) {
        NSMenuItem *pItem = [[NSMenuItem alloc] initWithTitle:preset action:@selector(menuSelectWakePhrase:) keyEquivalent:@""];
        pItem.target = self;
        pItem.representedObject = preset;
        pItem.state = [cfg.wakeWordPhrase.lowercaseString isEqualToString:preset.lowercaseString] ? NSControlStateValueOn : NSControlStateValueOff;
        [wakeMenu addItem:pItem];
    }
    NSMenuItem *customWake = [[NSMenuItem alloc] initWithTitle:@"自訂喚醒詞…" action:@selector(menuCustomizeWakePhrase) keyEquivalent:@""];
    customWake.target = self;
    [self applySymbol:@"pencil" tint:nil toMenuItem:customWake];
    [wakeMenu addItem:customWake];

    [wakeMenu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *testGreet = [[NSMenuItem alloc] initWithTitle:@"試聽喚醒回應語音" action:@selector(menuTestWakeGreeting) keyEquivalent:@""];
    testGreet.target = self;
    [self applySymbol:@"play.circle" tint:nil toMenuItem:testGreet];
    [wakeMenu addItem:testGreet];

    NSMenuItem *wakeTip = [[NSMenuItem alloc] initWithTitle:@"提示：待命喚醒會常駐麥克風（聽音樂時可隨時關閉）" action:nil keyEquivalent:@""];
    wakeTip.enabled = NO;
    [wakeMenu addItem:wakeTip];

    NSString *wakeParentTitle = cfg.wakeWordEnabled
        ? [NSString stringWithFormat:@"語音喚醒：開啟（%@）", cfg.wakeWordPhrase]
        : [NSString stringWithFormat:@"語音喚醒：關閉（%@）", cfg.wakeWordPhrase];
    NSMenuItem *wakeParent = [[NSMenuItem alloc] initWithTitle:wakeParentTitle action:nil keyEquivalent:@""];
    [self applySymbol:@"waveform.badge.mic" tint:(cfg.wakeWordEnabled ? NSColor.controlAccentColor : nil) toMenuItem:wakeParent];
    wakeParent.submenu = wakeMenu;
    [menu addItem:wakeParent];

    [menu addItem:[NSMenuItem separatorItem]];

    // Mode submenu
    NSMenu *modeMenu = [[NSMenu alloc] init];
    for (NSNumber *mn in @[@(SrutiModeAssistant), @(SrutiModeDictate)]) {
        SrutiMode m = (SrutiMode)mn.integerValue;
        NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:SrutiModeDisplayName(m) action:@selector(menuSelectMode:) keyEquivalent:@""];
        it.target = self;
        it.tag = m;
        it.state = (cfg.mode == m) ? NSControlStateValueOn : NSControlStateValueOff;
        [self applySymbol:(m == SrutiModeDictate ? @"text.quote" : @"bubble.left.and.bubble.right") tint:nil toMenuItem:it];
        [modeMenu addItem:it];
    }
    NSMenuItem *modeParent = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"預設模式：%@", SrutiModeDisplayName(cfg.mode)] action:nil keyEquivalent:@""];
    [self applySymbol:@"slider.horizontal.3" tint:nil toMenuItem:modeParent];
    modeParent.submenu = modeMenu;
    [menu addItem:modeParent];

    // Recognition Language submenu
    NSMenu *langMenu = [[NSMenu alloc] init];
    NSArray<NSArray<NSString *> *> *langs = @[
        @[@"zh-TW", @"繁體中文 (zh-TW)"],
        @[@"zh-CN", @"簡體中文 (zh-CN)"],
        @[@"en-GB", @"English UK (en-GB)"],
        @[@"de-DE", @"Deutsch (de-DE)"]
    ];
    for (NSArray<NSString *> *pair in langs) {
        NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:pair[1] action:@selector(menuSelectLocale:) keyEquivalent:@""];
        it.target = self;
        it.representedObject = pair[0];
        it.state = [cfg.localeIdentifier isEqualToString:pair[0]] ? NSControlStateValueOn : NSControlStateValueOff;
        [langMenu addItem:it];
    }
    NSMenuItem *langParent = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"辨識語言：%@", cfg.localeIdentifier] action:nil keyEquivalent:@""];
    [self applySymbol:@"globe" tint:nil toMenuItem:langParent];
    langParent.submenu = langMenu;
    [menu addItem:langParent];

    // Silence Timeout submenu
    NSMenu *silMenu = [[NSMenu alloc] init];
    NSArray<NSArray *> *silOpts = @[
        @[@1.8, @"快速停頓送出（1.8 秒）"],
        @[@2.2, @"標準停頓送出（2.2 秒）"],
        @[@3.5, @"從容思考停頓（3.5 秒）"],
        @[@0.0, @"不自動停止（再按快捷鍵送出）"]
    ];
    for (NSArray *opt in silOpts) {
        double sec = [opt[0] doubleValue];
        NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:opt[1] action:@selector(menuSelectSilence:) keyEquivalent:@""];
        it.target = self;
        it.representedObject = opt[0];
        it.state = (fabs(cfg.silenceTimeout - sec) < 0.05) ? NSControlStateValueOn : NSControlStateValueOff;
        [silMenu addItem:it];
    }
    NSString *silTitle = cfg.silenceTimeout <= 0.1
        ? @"停頓自動送出：手動"
        : [NSString stringWithFormat:@"停頓自動送出：%.1f 秒", cfg.silenceTimeout];
    NSMenuItem *silParent = [[NSMenuItem alloc] initWithTitle:silTitle action:nil keyEquivalent:@""];
    [self applySymbol:@"timer" tint:nil toMenuItem:silParent];
    silParent.submenu = silMenu;
    [menu addItem:silParent];

    [menu addItem:[NSMenuItem separatorItem]];

    // Voice Timbre submenu (Minimal 3-voice auto-switching: Xiaoxiao ZH + Sonia UK + Seraphina DE)
    NSMenu *voiceMenu = [[NSMenu alloc] init];

    [voiceMenu addItem:[self makeSectionHeader:@"三語自動切換（點擊試聽）"]];

    NSMenuItem *zhItem = [[NSMenuItem alloc] initWithTitle:@"中文：曉曉（清晰明快女聲）"
                                                    action:@selector(menuSelectEdgeVoice:) keyEquivalent:@""];
    zhItem.target = self;
    zhItem.representedObject = @"zh-CN-XiaoxiaoNeural";
    zhItem.state = NSControlStateValueOn;
    [self applySymbol:@"waveform" tint:nil toMenuItem:zhItem];
    [voiceMenu addItem:zhItem];

    NSMenuItem *enItem = [[NSMenuItem alloc] initWithTitle:@"英式英文：Sonia（標準英音女聲）"
                                                    action:@selector(menuSelectEdgeEnVoice:) keyEquivalent:@""];
    enItem.target = self;
    enItem.representedObject = @"en-GB-SoniaNeural";
    enItem.state = NSControlStateValueOn;
    [self applySymbol:@"waveform" tint:nil toMenuItem:enItem];
    [voiceMenu addItem:enItem];

    NSMenuItem *deItem = [[NSMenuItem alloc] initWithTitle:@"德語：Seraphina（多語自然女聲）"
                                                    action:@selector(menuSelectEdgeDeVoice:) keyEquivalent:@""];
    deItem.target = self;
    deItem.representedObject = @"de-DE-SeraphinaMultilingualNeural";
    deItem.state = NSControlStateValueOn;
    [self applySymbol:@"waveform" tint:nil toMenuItem:deItem];
    [voiceMenu addItem:deItem];

    [voiceMenu addItem:[NSMenuItem separatorItem]];

    // Speech Rate submenu inside voice menu
    NSMenu *rateMenu = [[NSMenu alloc] init];
    for (NSArray *r in @[@[@0.92, @"0.9x 沉穩"], @[@1.00, @"1.0x 標準"], @[@1.08, @"1.1x 明快"], @[@1.20, @"1.2x 快速"]]) {
        NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:r[1] action:@selector(menuSelectRate:) keyEquivalent:@""];
        it.target = self;
        it.representedObject = r[0];
        it.state = (fabsf(cfg.speechRateMultiplier - [r[0] floatValue]) < 0.05f) ? NSControlStateValueOn : NSControlStateValueOff;
        [rateMenu addItem:it];
    }
    NSMenuItem *rateParent = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"語音語速：%.2fx", cfg.speechRateMultiplier] action:nil keyEquivalent:@""];
    [self applySymbol:@"gauge.with.needle" tint:nil toMenuItem:rateParent];
    rateParent.submenu = rateMenu;
    [voiceMenu addItem:rateParent];

    NSMenuItem *voiceParent = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"語音音色：%@", [self currentVoiceLabel]] action:nil keyEquivalent:@""];
    [self applySymbol:@"speaker.wave.2.fill" tint:nil toMenuItem:voiceParent];
    voiceParent.submenu = voiceMenu;
    [menu addItem:voiceParent];

    // Personal Dictionary & History
    NSMenuItem *dictItem = [[NSMenuItem alloc] initWithTitle:@"編輯個人詞典與語音片段…" action:@selector(menuOpenDictionary) keyEquivalent:@""];
    dictItem.target = self;
    [self applySymbol:@"book.closed" tint:nil toMenuItem:dictItem];
    [menu addItem:dictItem];

    NSMenu *histMenu = [[NSMenu alloc] init];
    NSArray<NSDictionary *> *hist = [[SrutiPersonalStore shared] recentHistory];
    if (hist.count == 0) {
        NSMenuItem *empty = [[NSMenuItem alloc] initWithTitle:@"尚無聽寫記錄" action:nil keyEquivalent:@""];
        empty.enabled = NO;
        [histMenu addItem:empty];
    } else {
        for (NSDictionary *entry in hist) {
            NSString *txt = entry[@"text"] ?: @"";
            NSString *preview = [[txt stringByReplacingOccurrencesOfString:@"\n" withString:@" "] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (preview.length > 34) preview = [[preview substringToIndex:34] stringByAppendingString:@"…"];
            NSString *title = [NSString stringWithFormat:@"[%@] %@", entry[@"time"] ?: @"", preview];
            NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:title action:@selector(menuCopyHistoryEntry:) keyEquivalent:@""];
            it.target = self;
            it.representedObject = txt;
            [self applySymbol:@"doc.on.doc" tint:nil toMenuItem:it];
            [histMenu addItem:it];
        }
        [histMenu addItem:[NSMenuItem separatorItem]];
        NSMenuItem *clrH = [[NSMenuItem alloc] initWithTitle:@"清除歷史記錄" action:@selector(menuClearHistory) keyEquivalent:@""];
        clrH.target = self;
        [self applySymbol:@"trash" tint:nil toMenuItem:clrH];
        [histMenu addItem:clrH];
    }
    NSMenuItem *histParent = [[NSMenuItem alloc] initWithTitle:@"最近聽寫記錄" action:nil keyEquivalent:@""];
    [self applySymbol:@"clock.arrow.circlepath" tint:nil toMenuItem:histParent];
    histParent.submenu = histMenu;
    [menu addItem:histParent];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *speakItem = [[NSMenuItem alloc] initWithTitle:@"語音唸出對話回覆" action:@selector(menuToggleSpeak) keyEquivalent:@""];
    speakItem.target = self;
    speakItem.state = cfg.speakReplies ? NSControlStateValueOn : NSControlStateValueOff;
    [self applySymbol:@"speaker.wave.2" tint:nil toMenuItem:speakItem];
    [menu addItem:speakItem];

    NSMenuItem *pasteItem = [[NSMenuItem alloc] initWithTitle:@"聽寫／改寫完成自動貼上（⌘V）" action:@selector(menuToggleAutoPaste) keyEquivalent:@""];
    pasteItem.target = self;
    pasteItem.state = cfg.autoPaste ? NSControlStateValueOn : NSControlStateValueOff;
    [self applySymbol:@"doc.on.clipboard" tint:nil toMenuItem:pasteItem];
    [menu addItem:pasteItem];

    NSMenuItem *restoreClipItem = [[NSMenuItem alloc] initWithTitle:@"貼上後自動還原原剪貼簿" action:@selector(menuToggleRestoreClipboard) keyEquivalent:@""];
    restoreClipItem.target = self;
    restoreClipItem.state = cfg.restoreClipboard ? NSControlStateValueOn : NSControlStateValueOff;
    [self applySymbol:@"arrow.uturn.backward.circle" tint:nil toMenuItem:restoreClipItem];
    [menu addItem:restoreClipItem];

    NSMenuItem *thinkItem = [[NSMenuItem alloc] initWithTitle:@"開啟 Gemma 4 深度思考（較慢）" action:@selector(menuToggleThink) keyEquivalent:@""];
    thinkItem.target = self;
    thinkItem.state = cfg.enableThinking ? NSControlStateValueOn : NSControlStateValueOff;
    [self applySymbol:@"sparkles" tint:nil toMenuItem:thinkItem];
    [menu addItem:thinkItem];

    NSMenuItem *autoItem = [[NSMenuItem alloc] initWithTitle:@"開機自動啟動 Śruti" action:@selector(menuToggleAutostart) keyEquivalent:@""];
    autoItem.target = self;
    autoItem.state = [self isAutostartEnabled] ? NSControlStateValueOn : NSControlStateValueOff;
    [self applySymbol:@"power" tint:nil toMenuItem:autoItem];
    [menu addItem:autoItem];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *quit = [[NSMenuItem alloc] initWithTitle:@"結束 Śruti" action:@selector(menuQuit) keyEquivalent:@"q"];
    quit.target = self;
    [self applySymbol:@"xmark.circle" tint:nil toMenuItem:quit];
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
        else if (hkId == 4) [s triggerSpeakToEdit];
    };

    _wakeWord.onWakeDetected = ^(NSString *trailingCommand) {
        __strong typeof(ws) s = ws;
        if (s) [s handleWakeWordTriggeredWithTrailing:trailingCommand];
    };
    _wakeWord.onError = ^(NSString *msg) {
        __strong typeof(ws) s = ws;
        if (s && msg.length > 0) [s->_hud setStatus:msg color:NSColor.systemOrangeColor listening:NO];
    };

    _speech.onAudioLevel = ^(float level) {
        __strong typeof(ws) s = ws;
        if (s) [s->_hud setAudioLevel:level active:s->_speech.isListening];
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
            NSString *retryHint = SrutiConfig.shared.wakeWordEnabled
                ? [NSString stringWithFormat:@"沒聽到聲音 · 說「%@」或按 ⌥Space 再試", SrutiConfig.shared.wakeWordPhrase]
                : @"沒聽到聲音 · 按 ⌥Space 再試一次";
            [s->_hud setStatus:retryHint color:NSColor.systemYellowColor listening:NO];
            [s syncWakeWordState];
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
        [s->_hud presentAnimated];
        [s syncWakeWordState];
    };

    _speaker.onStateChange = ^(BOOL speaking) {
        __strong typeof(ws) s = ws;
        if (!s) return;
        s->_isSpeaking = speaking;
        [s->_hud setSpeaking:speaking];
        [s syncWakeWordState];
    };
    _speaker.onNotice = ^(NSString *notice) {
        __strong typeof(ws) s = ws;
        if (s) [s->_hud setStatus:notice color:NSColor.systemOrangeColor listening:NO];
    };

    _hud.onMicToggle = ^{ [ws toggleListeningWithOverride:nil]; };
    _hud.onModeSelect = ^(SrutiMode mode) {
        __strong typeof(ws) s = ws;
        if (!s) return;
        SrutiConfig.shared.mode = mode;
        [s->_hud setStatus:[NSString stringWithFormat:@"已切換：%@", SrutiModeDisplayName(mode)] color:NSColor.systemGreenColor listening:NO];
        [s rebuildMenu];
    };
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
        s->_capturedSelection = nil;
        [s->_hud setTranscript:@""];
        [s->_hud setResponse:@""];
        [s->_hud setContextBadge:nil];
        [s->_hud setStatus:@"對話已清空 · 按 ⌥Space 說話" color:NSColor.systemGreenColor listening:NO];
    };
    _hud.onClose = ^{
        __strong typeof(ws) s = ws;
        if (!s) return;
        s->_isHandlingWakeGreeting = NO;
        s->_isProcessingLLM = NO;
        [s->_speech cancel];
        [s->_speaker stop];
        [s updateStatusIconListening:NO];
        [s->_hud dismissAnimated];
        [s rebuildMenu];
        [s syncWakeWordState];
    };
}

- (void)captureSelectionWithCompletion:(void (^)(NSString *selected))completion {
    NSString *axSel = SrutiTryReadAXSelectedText();
    if (axSel.length > 0) {
        completion(axSel);
        return;
    }
    if (!AXIsProcessTrusted()) {
        completion(nil);
        return;
    }
    // Fallback: snapshot clipboard, fire Cmd+C, read selection, restore clipboard
    NSArray *snap = SrutiSnapshotPasteboard();
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    NSInteger beforeCount = pb.changeCount;
    SrutiPostCmdKey((CGKeyCode)kVK_ANSI_C);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(130 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
        NSString *captured = nil;
        if (pb.changeCount != beforeCount) {
            captured = [[pb stringForType:NSPasteboardTypeString]
                        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            NSInteger afterCopyCount = pb.changeCount;
            SrutiRestorePasteboard(snap, afterCopyCount);
        }
        completion(captured.length > 0 ? captured : nil);
    });
}

- (void)triggerSpeakToEdit {
    if (_speech.isListening) {
        [_speech stopAndFinish];
        return;
    }
    SrutiAppContext *ctx = [SrutiAppContext captureFrontmostExcludingSelf];
    if (ctx) _capturedAppContext = ctx;

    __weak typeof(self) ws = self;
    [self captureSelectionWithCompletion:^(NSString *selected) {
        __strong typeof(ws) s = ws;
        if (!s) return;
        if (selected.length == 0) {
            // Fallback to clipboard text if nothing is selected
            selected = [s readClipboardString];
        }
        if (selected.length == 0) {
            [s->_hud presentAnimated];
            [s->_hud setContextBadge:@"選字改寫"];
            [s->_hud setStatus:@"請先選取一段文字（或複製到剪貼簿），再按 ⌥E 說出改寫指令" color:NSColor.systemOrangeColor listening:NO];
            return;
        }
        s->_capturedSelection = selected;
        [s toggleListeningWithOverride:@(SrutiModeSpeakEdit)];
    }];
}

- (void)toggleListeningWithOverride:(NSNumber *)overrideMode {
    [_wakeWord stop];
    [_speaker stop];
    if (_speech.isListening) {
        [_speech stopAndFinish];
        return;
    }
    SrutiAppContext *ctx = [SrutiAppContext captureFrontmostExcludingSelf];
    if (ctx) _capturedAppContext = ctx;

    _activeOneShotMode = overrideMode;
    SrutiMode effective = overrideMode ? (SrutiMode)overrideMode.integerValue : SrutiConfig.shared.mode;
    [_hud presentAnimated];
    if (effective == SrutiModeSpeakEdit) {
        [_hud setContextBadge:[NSString stringWithFormat:@"選字改寫 · %lu字", (unsigned long)_capturedSelection.length]];
    } else if (_capturedAppContext) {
        [_hud setContextBadge:_capturedAppContext.displayLabel];
    }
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
        NSTimeInterval sil = SrutiConfig.shared.silenceTimeout;
        NSString *stopHint = (sil <= 0.1) ? @"講完請再按快捷鍵" : [NSString stringWithFormat:@"停頓 %.1f 秒自動送出", sil];
        NSString *hint = nil;
        if (effective == SrutiModeSpeakEdit) {
            hint = [NSString stringWithFormat:@"請說改寫指令（例如：縮短、改正式、翻成德文 · %@）…", stopHint];
        } else if (effective == SrutiModeDictate) {
            hint = [NSString stringWithFormat:@"Typeless 聽寫中（%@）…", stopHint];
        } else {
            hint = [NSString stringWithFormat:@"正在聆聽（%@）…", stopHint];
        }
        [s->_hud setStatus:hint color:NSColor.systemRedColor listening:YES];
        [s->_hud setTranscript:@"🎙 聆聽中…"];
        NSArray<NSString *> *vocab = [[SrutiPersonalStore shared] vocabularyTerms];
        [s->_speech startListeningWithLocale:SrutiConfig.shared.localeIdentifier
                           contextualStrings:vocab
                              silenceTimeout:sil];
    }];
}

- (void)toggleHUD {
    if (_hud.isVisible) [_hud dismissAnimated];
    else [_hud presentAnimated];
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

    SrutiPersonalStore *store = [SrutiPersonalStore shared];
    NSString *lower = text.lowercaseString;

    // Speak-to-Edit Selected Text mode (Typeless "Speak to Edit")
    if (mode == SrutiModeSpeakEdit && _capturedSelection.length > 0) {
        NSString *selected = _capturedSelection;
        _capturedSelection = nil;
        BOOL isQueryOnly = [self string:lower containsAny:@[@"解釋", @"解释", @"什麼意思", @"什么意思", @"分析", @"評論", @"评价", @"問", @"總結一下給我聽"]];
        NSString *sys = isQueryOnly
            ? @"你是語文學與寫作助手。請根據使用者選取的文字回答其問題，簡潔準確，使用現代繁體中文。"
            : [NSString stringWithFormat:
               @"你是 Typeless 風格的行內文字編輯器。請嚴格依照使用者的語音指令修改、翻譯或改寫「選取原文」。\n"
               @"規則：\n"
               @"1. 只輸出改寫後的最終正文，絕不加任何解釋、標題、引號或前後綴。\n"
               @"2. 保留原有的專有名詞與變音符號；中文改寫請使用曉暢明白的現代漢語。%@",
               [store vocabularyPromptInstruction]];
        NSString *userPrompt = [NSString stringWithFormat:@"語音指令：%@\n\n選取原文：\n%@", text, selected];
        [self runSingleTaskWithStatus:(isQueryOnly ? @"Gemma 4 正在解讀選取文字…" : @"Gemma 4 正在依語音指令改寫選字…")
                               system:sys user:userPrompt images:nil
                            autoPaste:!isQueryOnly speak:isQueryOnly alwaysCopy:YES
                        obsidianTitle:nil historyMode:@"選字改寫"];
        return;
    }

    // Typeless Context-Aware Dictation mode
    if (mode == SrutiModeDictate) {
        // Instant Voice Snippet Expansion (zero LLM latency!)
        NSString *snippet = [store matchSnippetForSpokenText:text];
        if (snippet.length > 0) {
            [_hud setResponse:snippet];
            [store recordHistoryText:snippet mode:@"語音片段" app:_capturedAppContext.appName];
            [self rebuildMenu];
            [self deliverFinalText:snippet autoPaste:YES alwaysCopy:YES];
            return;
        }

        NSString *ctxHint = _capturedAppContext ? _capturedAppContext.tonePrompt : @"請整理為自然流暢的現代書面語。";
        NSString *dictPrompt = [NSString stringWithFormat:
            @"你是 Typeless 風格的本機智能語音潤飾引擎。\n"
            @"任務：將使用者的口述語音轉寫整理成可直接貼上使用的成品文字。\n"
            @"核心規則：\n"
            @"1. 去口癖與重複：移除「那個、就是、然後、嗯、呃、um、uh」等贅詞與口吃重複。\n"
            @"2. 中途自我更正（Auto-Edit）：若說話者中途改口（例如「三點…不對改四點」、「呃我是說…」），直接刪除被否定的前半段，只保留最終正確意思。\n"
            @"3. 智能排版：若口述列舉多項要點（第一／第二／首先／其次等），自動排版為清晰的條列或編號清單。\n"
            @"4. 情境語氣：%@\n"
            @"5. 只輸出最終成品正文，絕不加任何解釋、引號或前言。%@",
            ctxHint, [store vocabularyPromptInstruction]];

        [self runSingleTaskWithStatus:[NSString stringWithFormat:@"Gemma 4 正在潤飾（%@）…", _capturedAppContext.displayLabel ?: @"Typeless"]
                               system:dictPrompt user:text images:nil
                            autoPaste:YES speak:NO alwaysCopy:YES
                        obsidianTitle:nil historyMode:@"Typeless 聽寫"];
        return;
    }

    // 0. Voice toggle to disable hands-free wake word
    if ([self string:lower containsAny:@[@"關閉喚醒", @"关闭唤醒", @"關閉語音喚醒", @"关闭语音唤醒", @"暫停喚醒", @"暂停唤醒", @"turn off wake word"]]) {
        SrutiConfig.shared.wakeWordEnabled = NO;
        [self syncWakeWordState];
        [self rebuildMenu];
        [_hud setResponse:@"已關閉免鍵盤語音喚醒。需要時可在選單列重新開啟，或按 ⌥Space 呼叫我。"];
        [_hud setStatus:@"語音喚醒已關閉" color:NSColor.systemGreenColor listening:NO];
        if (SrutiConfig.shared.speakReplies) [_speaker speak:@"好的，已關閉語音喚醒。"];
        return;
    }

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
                                     user:prompt images:@[b64] autoPaste:NO speak:NO alwaysCopy:YES
                            obsidianTitle:nil historyMode:@"視覺 OCR"];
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
                                     user:clip images:nil autoPaste:YES speak:NO alwaysCopy:YES
                            obsidianTitle:nil historyMode:@"離線翻譯"];
            return;
        }
    }

    // 4. Clipboard Academic Polish
    if ([self string:lower containsAny:@[@"潤飾", @"润色", @"改寫", @"改写", @"去口癖"]] && mentionsClip) {
        NSString *clip = [self readClipboardString];
        if (clip.length > 0) {
            [self runSingleTaskWithStatus:@"Gemma 4 正在潤飾剪貼簿內容…"
                                   system:@"你是人文學術編輯。請將以下文字潤飾為流暢、嚴謹的學術書面語（若為中文用現代繁體中文，保留專有名詞，不造古董文言腔），只輸出潤飾後正文。"
                                     user:clip images:nil autoPaste:YES speak:NO alwaysCopy:YES
                            obsidianTitle:nil historyMode:@"學術潤飾"];
            return;
        }
    }

    // 5. BibTeX Conversion
    if ([self string:lower containsAny:@[@"bibtex", @"書目", @"书目", @"引文格式"]]) {
        NSString *src = [self readClipboardString];
        if (src.length == 0) src = text;
        [self runSingleTaskWithStatus:@"Gemma 4 正在轉換標準 BibTeX…"
                               system:@"你是 BibTeX 專家。請將輸入文字轉成標準 BibTeX（保留原語種與變音符號，不編造欄位），只輸出 ```bibtex ... ```。"
                                 user:src images:nil autoPaste:YES speak:NO alwaysCopy:YES
                        obsidianTitle:nil historyMode:@"BibTeX"];
        return;
    }

    // 6. Save Voice Note directly to Obsidian
    if ([self string:lower containsAny:@[@"記到 obsidian", @"存到 obsidian", @"存筆記", @"記筆記", @"寫筆記", @"存笔记", @"记笔记"]]) {
        NSDateFormatter *df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"yyyy-MM-dd";
        NSString *today = [df stringFromDate:[NSDate date]];
        [self runSingleTaskWithStatus:@"Gemma 4 正在整理並存入 Obsidian…"
                               system:[NSString stringWithFormat:@"請將使用者的語音筆記整理成一份簡潔的 Obsidian Markdown 筆記，開頭附 YAML frontmatter（date: %@, tags: [2-4個相關標籤]），並分段整理重點。", today]
                                 user:text images:nil autoPaste:NO speak:NO alwaysCopy:YES
                        obsidianTitle:@"Śruti 語音筆記" historyMode:@"Obsidian 筆記"];
        return;
    }

    // 7. General Multi-Turn Voice Chat
    [self runMultiTurnChat:text];
}

- (void)deliverFinalText:(NSString *)text autoPaste:(BOOL)autoPaste alwaysCopy:(BOOL)alwaysCopy {
    if (autoPaste && SrutiConfig.shared.autoPaste) {
        BOOL pasted = [self pasteText:text restoreClipboard:SrutiConfig.shared.restoreClipboard];
        if (pasted) {
            NSString *msg = SrutiConfig.shared.restoreClipboard
                ? @"完成 · 已自動貼入並保留原剪貼簿"
                : @"完成 · 已自動貼入目前視窗";
            [_hud setStatus:msg color:NSColor.systemGreenColor listening:NO];
        } else {
            [self copyToPasteboard:text];
            [_hud setStatus:@"完成 · 已複製（開啟輔助使用權限可自動貼上）" color:NSColor.systemGreenColor listening:NO];
        }
    } else if (alwaysCopy) {
        [self copyToPasteboard:text];
        [_hud setStatus:@"完成 · 已複製到剪貼簿（按 ⌘V 貼上）" color:NSColor.systemGreenColor listening:NO];
    } else {
        [_hud setStatus:@"完成 · 按 ⌥Space 繼續" color:NSColor.systemGreenColor listening:NO];
    }
}

- (void)runSingleTaskWithStatus:(NSString *)status
                         system:(NSString *)system
                           user:(NSString *)user
                         images:(NSArray<NSString *> *)images
                      autoPaste:(BOOL)autoPaste
                          speak:(BOOL)speak
                     alwaysCopy:(BOOL)alwaysCopy
                  obsidianTitle:(NSString *)obsidianTitle
                    historyMode:(NSString *)historyMode {
    [_hud setStatus:status color:NSColor.systemOrangeColor listening:NO];
    [_hud setResponse:@""];
    _isProcessingLLM = YES;
    [_wakeWord stop];
    NSMutableDictionary *userMsg = [@{@"role": @"user", @"content": user} mutableCopy];
    if (images.count > 0) userMsg[@"images"] = images;
    NSArray *msgs = @[@{@"role": @"system", @"content": system}, userMsg];

    BOOL speakLive = speak && SrutiConfig.shared.speakReplies;
    if (speakLive) [_speaker beginUtterance];
    __weak typeof(self) ws = self;
    [_ollama streamChatWithMessages:msgs model:SrutiConfig.shared.modelName think:SrutiConfig.shared.enableThinking
        onDelta:^(NSString *chunk) {
            __strong typeof(ws) s = ws;
            if (!s) return;
            [s->_hud appendResponse:chunk];
            if (speakLive) [s->_speaker feedText:chunk];
        }
        onComplete:^(NSString *full, NSError *err) {
            __strong typeof(ws) s = ws;
            if (!s) return;
            s->_isProcessingLLM = NO;
            if (err) {
                if (speakLive) [s->_speaker stop];
                [s->_hud setStatus:[NSString stringWithFormat:@"失敗：%@", err.localizedDescription] color:NSColor.systemRedColor listening:NO];
                [s syncWakeWordState];
                return;
            }
            NSString *cleaned = [[SrutiPersonalStore shared] applyReplacementsToText:full];
            if (![cleaned isEqualToString:full]) {
                [s->_hud setResponse:cleaned];
            }
            [[SrutiPersonalStore shared] recordHistoryText:cleaned mode:historyMode app:s->_capturedAppContext.appName];
            [s rebuildMenu];

            if (obsidianTitle) {
                [s saveNoteToObsidian:obsidianTitle body:cleaned];
                if (alwaysCopy) [s copyToPasteboard:cleaned];
            } else {
                [s deliverFinalText:cleaned autoPaste:autoPaste alwaysCopy:alwaysCopy];
            }
            if (speakLive) [s->_speaker endUtterance];
            [s syncWakeWordState];
        }];
}

- (void)runMultiTurnChat:(NSString *)userText {
    [_hud setStatus:@"Gemma 4 正在回覆…" color:NSColor.systemOrangeColor listening:NO];
    [_hud setResponse:@""];
    _isProcessingLLM = YES;
    [_wakeWord stop];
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

    BOOL speakLive = SrutiConfig.shared.speakReplies;
    if (speakLive) [_speaker beginUtterance];
    __weak typeof(self) ws = self;
    [_ollama streamChatWithMessages:_history model:SrutiConfig.shared.modelName think:SrutiConfig.shared.enableThinking
        onDelta:^(NSString *chunk) {
            __strong typeof(ws) s = ws;
            if (!s) return;
            [s->_hud appendResponse:chunk];
            if (speakLive) [s->_speaker feedText:chunk];
        }
        onComplete:^(NSString *full, NSError *err) {
            __strong typeof(ws) s = ws;
            if (!s) return;
            s->_isProcessingLLM = NO;
            if (err) {
                if (speakLive) [s->_speaker stop];
                [s->_hud setStatus:[NSString stringWithFormat:@"連線失敗：%@", err.localizedDescription] color:NSColor.systemRedColor listening:NO];
                [s syncWakeWordState];
                return;
            }
            [s->_history addObject:@{@"role": @"assistant", @"content": full}];
            [[SrutiPersonalStore shared] recordHistoryText:full mode:@"對話" app:s->_capturedAppContext.appName];
            [s rebuildMenu];
            [s copyToPasteboard:full];
            NSString *doneHint = SrutiConfig.shared.wakeWordEnabled
                ? [NSString stringWithFormat:@"完成 · 已複製 · 說「%@」或按 ⌥Space 繼續", SrutiConfig.shared.wakeWordPhrase]
                : @"完成 · 已複製 · 按 ⌥Space 繼續對話";
            [s->_hud setStatus:doneHint color:NSColor.systemGreenColor listening:NO];
            if (speakLive) [s->_speaker endUtterance];
            [s syncWakeWordState];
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

- (BOOL)pasteText:(NSString *)text restoreClipboard:(BOOL)restore {
    if (!AXIsProcessTrusted()) return NO;
    NSArray *snapshot = restore ? SrutiSnapshotPasteboard() : nil;
    [self copyToPasteboard:text];
    NSInteger expectedCount = NSPasteboard.generalPasteboard.changeCount;
    SrutiPostCmdKey((CGKeyCode)kVK_ANSI_V);
    if (restore && snapshot.count > 0) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(750 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
            SrutiRestorePasteboard(snapshot, expectedCount);
        });
    }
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

- (void)refreshHealth {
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
    [_speaker checkLocalVoiceServerHealth:^(BOOL ok, NSString *engineName) {
        __strong typeof(ws) s = ws;
        if (!s) return;
        s->_voiceServerHealthy = ok;
        s->_voiceServerEngine = engineName;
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

- (void)menuRefreshHealth { [self refreshHealth]; }
- (void)menuToggleListen { [self toggleListeningWithOverride:nil]; }
- (void)menuTriggerDictate { [self toggleListeningWithOverride:@(SrutiModeDictate)]; }
- (void)menuTriggerSpeakEdit { [self triggerSpeakToEdit]; }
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
        if (SrutiConfig.shared.wakeWordEnabled) {
            [_speaker prewarmWakeGreeting];
            [_wakeWord stop];
            [self syncWakeWordState];
        }
    }
}

- (void)menuToggleWakeWord {
    BOOL next = !SrutiConfig.shared.wakeWordEnabled;
    SrutiConfig.shared.wakeWordEnabled = next;
    if (next) {
        [_speaker prewarmWakeGreeting];
        [self ensureWakeWordPermissionsAndStart:YES];
    } else {
        [self syncWakeWordState];
        [self rebuildMenu];
        [_hud setStatus:@"已關閉免鍵盤語音喚醒 · 可按 ⌥Space 呼叫" color:NSColor.systemGreenColor listening:NO];
    }
}

- (void)menuToggleWakeGreeting {
    SrutiConfig.shared.wakeGreetingEnabled = !SrutiConfig.shared.wakeGreetingEnabled;
    if (SrutiConfig.shared.wakeGreetingEnabled) [_speaker prewarmWakeGreeting];
    [self rebuildMenu];
}

- (void)menuSelectWakePhrase:(NSMenuItem *)sender {
    if ([sender.representedObject isKindOfClass:[NSString class]]) {
        SrutiConfig.shared.wakeWordPhrase = sender.representedObject;
        [self rebuildMenu];
        [self updateStatusIconListening:_speech.isListening];
        if (SrutiConfig.shared.wakeWordEnabled) {
            [_wakeWord stop];
            [self syncWakeWordState];
        }
        [_hud setStatus:[NSString stringWithFormat:@"喚醒詞已更新為「%@」", SrutiConfig.shared.wakeWordPhrase]
                  color:NSColor.controlAccentColor listening:NO];
    }
}

- (void)menuCustomizeWakePhrase {
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"自訂語音喚醒詞";
    alert.informativeText = @"輸入你喜歡的啟動詞（例如 Hi Śruti、Hey Śruti、嗨小夏）：";
    [alert addButtonWithTitle:@"儲存"];
    [alert addButtonWithTitle:@"取消"];
    NSTextField *input = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 260, 24)];
    input.stringValue = SrutiConfig.shared.wakeWordPhrase;
    alert.accessoryView = input;
    [alert.window setInitialFirstResponder:input];
    if ([alert runModal] == NSAlertFirstButtonReturn) {
        NSString *val = [input.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (val.length >= 2) {
            SrutiConfig.shared.wakeWordPhrase = val;
            [self rebuildMenu];
            [self updateStatusIconListening:_speech.isListening];
            if (SrutiConfig.shared.wakeWordEnabled) {
                [_wakeWord stop];
                [self syncWakeWordState];
            }
        }
    }
}

- (void)menuTestWakeGreeting {
    [_wakeWord stop];
    [_speech cancel];
    [_speaker playWakeGreetingWithCompletion:^{
        [self syncWakeWordState];
    }];
}
- (void)menuSelectSilence:(NSMenuItem *)sender {
    if ([sender.representedObject isKindOfClass:[NSNumber class]]) {
        SrutiConfig.shared.silenceTimeout = [sender.representedObject doubleValue];
        [self rebuildMenu];
    }
}
- (void)menuSelectEdgeVoice:(NSMenuItem *)sender {
    if ([sender.representedObject isKindOfClass:[NSString class]]) {
        [_speech cancel];
        [self updateStatusIconListening:NO];
        if (SrutiConfig.shared.edgeTTSBinaryPath.length == 0) {
            [self showAlert:@"未偵測到 edge-tts" message:@"請先執行：\npython3 -m venv ~/.local/venvs/sruti-tts\n~/.local/venvs/sruti-tts/bin/pip install edge-tts"];
            return;
        }
        SrutiConfig.shared.useLocalVoiceClone = NO;
        SrutiConfig.shared.edgeVoiceName = sender.representedObject;
        [self rebuildMenu];
        [_speaker speak:@"你好，我是曉曉，現在由我為你清晰明快地朗讀中文回覆。"];
    }
}
- (void)menuSelectEdgeEnVoice:(NSMenuItem *)sender {
    if ([sender.representedObject isKindOfClass:[NSString class]]) {
        [_speech cancel];
        [self updateStatusIconListening:NO];
        SrutiConfig.shared.useLocalVoiceClone = NO;
        SrutiConfig.shared.edgeVoiceName = @"zh-CN-XiaoxiaoNeural";
        SrutiConfig.shared.edgeVoiceEn = sender.representedObject;
        [self rebuildMenu];
        [_speaker speak:@"Hello, this is your British English voice in Sruti. Clear, crisp, and ready to help."];
    }
}
- (void)menuSelectEdgeDeVoice:(NSMenuItem *)sender {
    if ([sender.representedObject isKindOfClass:[NSString class]]) {
        [_speech cancel];
        [self updateStatusIconListening:NO];
        SrutiConfig.shared.useLocalVoiceClone = NO;
        SrutiConfig.shared.edgeVoiceName = @"zh-CN-XiaoxiaoNeural";
        SrutiConfig.shared.edgeVoiceDe = sender.representedObject;
        [self rebuildMenu];
        [_speaker speak:@"Hallo, dies ist deine deutsche Stimme in Sruti. Klar, natürlich und jederzeit einsatzbereit."];
    }
}
- (void)menuSelectVoice:(NSMenuItem *)sender {
    if ([sender.representedObject isKindOfClass:[NSString class]]) {
        [_speech cancel];
        [self updateStatusIconListening:NO];
        SrutiConfig.shared.useLocalVoiceClone = NO;
        SrutiConfig.shared.edgeVoiceName = @"";
        SrutiConfig.shared.voiceIdentifier = sender.representedObject;
        [self rebuildMenu];
        [_speaker speak:[SrutiSpeaker testPhraseForCurrentVoice]];
    }
}
- (void)menuSelectRate:(NSMenuItem *)sender {
    if ([sender.representedObject isKindOfClass:[NSNumber class]]) {
        SrutiConfig.shared.speechRateMultiplier = [sender.representedObject floatValue];
        [self rebuildMenu];
    }
}
- (void)menuToggleLocalClone {
    SrutiConfig.shared.useLocalVoiceClone = !SrutiConfig.shared.useLocalVoiceClone;
    [self refreshHealth];
    if (SrutiConfig.shared.useLocalVoiceClone && !_voiceServerHealthy) {
        [_hud presentAnimated];
        [_hud setStatus:@"請先啟動本機克隆服務：python3 scripts/voice_server.py" color:NSColor.systemOrangeColor listening:NO];
    }
    [self rebuildMenu];
}
- (void)menuRecordVoiceSample {
    [_wakeWord stop];
    [_speaker stop];
    [_hud presentAnimated];
    [_hud setContextBadge:@"音色採樣"];
    [_hud setTranscript:[NSString stringWithFormat:@"請用自然語速朗讀下方句子（共 8 秒）：\n「%@」", kSrutiVoiceCloneSampleText]];
    [_hud setResponse:@"錄音將儲存於 ~/.config/sruti/voice_clone/ref.wav，供本機 Qwen3-TTS / F5-TTS 零樣本克隆你的音色。全程 100% 留在本機。"];

    __weak typeof(self) ws = self;
    [_speech requestPermissions:^(BOOL granted, NSString *errMsg) {
        __strong typeof(ws) s = ws;
        if (!s) return;
        if (!granted) {
            [s->_hud setStatus:(errMsg ?: @"缺少麥克風權限") color:NSColor.systemRedColor listening:NO];
            return;
        }
        SrutiConfig *cfg = SrutiConfig.shared;
        [s->_speech recordVoiceSampleToURL:cfg.voiceCloneWavURL duration:8.0
            onProgress:^(NSTimeInterval remaining, float level) {
                __strong typeof(ws) st = ws;
                if (!st) return;
                [st->_hud setAudioLevel:level active:(remaining > 0)];
                [st->_hud setStatus:[NSString stringWithFormat:@"正在錄製你的聲音樣本… 剩餘 %.1f 秒", remaining] color:NSColor.systemRedColor listening:YES];
            }
            completion:^(BOOL ok, NSString *err) {
                __strong typeof(ws) st = ws;
                if (!st) return;
                if (ok) {
                    [kSrutiVoiceCloneSampleText writeToURL:cfg.voiceCloneTextURL atomically:YES encoding:NSUTF8StringEncoding error:nil];
                    [st->_hud setStatus:@"聲音樣本錄製完成！已存至 ~/.config/sruti/voice_clone/ref.wav" color:NSColor.systemGreenColor listening:NO];
                    [st rebuildMenu];
                } else {
                    [st->_hud setStatus:[NSString stringWithFormat:@"錄音失敗：%@", err ?: @"未知錯誤"] color:NSColor.systemRedColor listening:NO];
                }
            }];
    }];
}
- (void)menuTestVoice {
    [_speech cancel];
    [self updateStatusIconListening:NO];
    [_speaker speak:[SrutiSpeaker testPhraseForCurrentVoice]];
}
- (void)menuAuthorizePersonalVoice {
    if (@available(macOS 14.0, *)) {
        __weak typeof(self) ws = self;
        [AVSpeechSynthesizer requestPersonalVoiceAuthorizationWithCompletionHandler:^(AVSpeechSynthesisPersonalVoiceAuthorizationStatus status) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(ws) s = ws;
                if (!s) return;
                [s rebuildMenu];
                if (status == AVSpeechSynthesisPersonalVoiceAuthorizationStatusAuthorized) {
                    [s showAlert:@"Apple 個人聲音已授權" message:@"如果你已在「系統設定 → 輔助使用 → 個人聲音」建立並訓練個人聲音，現在就能在「語音音色」選單中直接選用！"];
                } else {
                    [s showAlert:@"請在系統設定開啟個人聲音" message:@"請前往「系統設定 → 輔助使用 → 個人聲音」，建立你的個人聲音並開啟「允許 App 要求使用」。"];
                }
            });
        }];
    }
}
- (void)menuOpenVoiceSettings {
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.Accessibility-Settings.extension"]];
}
- (void)menuOpenDictionary {
    [[SrutiPersonalStore shared] ensureDefaultDictionaryExists];
    [NSWorkspace.sharedWorkspace openURL:SrutiConfig.shared.dictionaryFileURL];
}
- (void)menuCopyHistoryEntry:(NSMenuItem *)sender {
    if ([sender.representedObject isKindOfClass:[NSString class]]) {
        [self copyToPasteboard:sender.representedObject];
        [_hud setStatus:@"已從歷史記錄複製到剪貼簿（按 ⌘V 貼上）" color:NSColor.systemGreenColor listening:NO];
    }
}
- (void)menuClearHistory {
    [[SrutiPersonalStore shared] clearHistory];
    [self rebuildMenu];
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
- (void)menuToggleRestoreClipboard {
    SrutiConfig.shared.restoreClipboard = !SrutiConfig.shared.restoreClipboard;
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
    [_wakeWord stop];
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
