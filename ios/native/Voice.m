// Microphone input only runs after a tap, and only for on-device recognition.
typedef void (^VoiceResult)(NSString *text, NSString *error);
@interface YTVoiceInput : NSObject
@property (nonatomic, strong) AVAudioEngine *engine;
@property (nonatomic, strong) SFSpeechRecognizer *recognizer;
@property (nonatomic, strong) SFSpeechAudioBufferRecognitionRequest *request;
@property (nonatomic, strong) SFSpeechRecognitionTask *task;
@property (nonatomic, copy) VoiceResult reply;
@property (nonatomic) BOOL listening, tapped, recording;
@property (nonatomic) NSInteger token;
- (void)stop;
- (void)listen:(VoiceResult)result;
@end

@implementation YTVoiceInput
- (void)stop {
    _token++;
    _listening = NO;
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    if (_tapped) {
        [_engine.inputNode removeTapOnBus:0];
        _tapped = NO;
    }
    [_engine stop];
    [_request endAudio];
    [_task cancel];
    _task = nil;
    _engine = nil;
    _request = nil;
    _recognizer = nil;
    if (_recording) {
        AVAudioSession *audio = [AVAudioSession sharedInstance];
        [audio setActive:NO error:NULL];
        [audio setCategory:AVAudioSessionCategoryAmbient error:NULL];
        _recording = NO;
    }
    VoiceResult done = _reply;
    _reply = nil;
    if (done)
        done(nil, nil);
}
- (void)fail {
    VoiceResult done = _reply;
    _reply = nil;
    [self stop];
    if (done)
        done(nil, @"本机语音输入不可用。请检查麦克风、语音识别权限与中文离线语音支持，或使用键盘输入。");
}
- (void)listen:(VoiceResult)result {
    [self stop];
    _listening = YES;
    _reply = result;
    NSInteger token = _token;
    result(nil, nil);
    [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus status) {
        [[NSOperationQueue mainQueue] addOperationWithBlock:^{
            if (token != self.token)
                return;
            if (status != SFSpeechRecognizerAuthorizationStatusAuthorized) {
                [self fail];
                return;
            }
            [AVAudioApplication requestRecordPermissionWithCompletionHandler:^(BOOL granted) {
                [[NSOperationQueue mainQueue] addOperationWithBlock:^{
                    if (token != self.token)
                        return;
                    if (!granted) {
                        [self fail];
                        return;
                    }
                    [self record:token];
                }];
            }];
        }];
    }];
}
- (void)record:(NSInteger)token {
    _recognizer =
        [[SFSpeechRecognizer alloc] initWithLocale:[NSLocale localeWithLocaleIdentifier:@"zh-CN"]];
    if (!_recognizer.supportsOnDeviceRecognition) {
        [self fail];
        return;
    }
    AVAudioSession *audio = [AVAudioSession sharedInstance];
    if (![audio setCategory:AVAudioSessionCategoryRecord error:NULL]) {
        [self fail];
        return;
    }
    _recording = YES;
    if (![audio setActive:YES error:NULL]) {
        [self fail];
        return;
    }
    _engine = [[AVAudioEngine alloc] init];
    AVAudioInputNode *node = _engine.inputNode;
    AVAudioFormat *format = [node outputFormatForBus:0];
    if (!format.channelCount || format.sampleRate <= 0) {
        [self fail];
        return;
    }
    SFSpeechAudioBufferRecognitionRequest *request = [[SFSpeechAudioBufferRecognitionRequest alloc] init];
    _request = request;
    request.requiresOnDeviceRecognition = YES;
    request.shouldReportPartialResults = YES;
    [node installTapOnBus:0
               bufferSize:1024
                   format:format
                    block:^(AVAudioPCMBuffer *buffer, AVAudioTime *time) {
                        [request appendAudioPCMBuffer:buffer];
                    }];
    _tapped = YES;
    if (![_engine startAndReturnError:NULL]) {
        [self fail];
        return;
    }
    __weak YTVoiceInput *owner = self;
    _task = [_recognizer recognitionTaskWithRequest:request
                                      resultHandler:^(SFSpeechRecognitionResult *r, NSError *error) {
                                          [[NSOperationQueue mainQueue] addOperationWithBlock:^{
                                              YTVoiceInput *v = owner;
                                              if (!v || token != v.token)
                                                  return;
                                              if (r && v.reply)
                                                  v.reply(r.bestTranscription.formattedString, nil);
                                              if (error && !r)
                                                  [v fail];
                                              else if (r.isFinal || error)
                                                  [v stop];
                                          }];
                                      }];
    [self performSelector:@selector(stop) withObject:nil afterDelay:10];
}
@end
