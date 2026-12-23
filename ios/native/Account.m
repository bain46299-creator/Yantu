#import <AuthenticationServices/ASAuthorization.h>
#import <AuthenticationServices/ASAuthorizationAppleIDButton.h>
#import <AuthenticationServices/ASAuthorizationAppleIDProvider.h>
#import <AuthenticationServices/ASAuthorizationAppleIDCredential.h>
#import <AuthenticationServices/ASAuthorizationController.h>
#import <AuthenticationServices/ASAuthorizationError.h>
#import <Security/Security.h>

// Local identity only. Never ask for a password or persist an authorization code or token.
static NSDictionary *YTAccountQuery(void) {
    return @{
        (__bridge id)kSecClass : (__bridge id)kSecClassGenericPassword,
        (__bridge id)
        kSecAttrService : [NSBundle.mainBundle.bundleIdentifier stringByAppendingString:@".apple"],
        (__bridge id)kSecAttrAccount : @"local-profile"
    };
}
static NSDictionary *YTReadAccount(void) {
    NSMutableDictionary *query = YTAccountQuery().mutableCopy;
    query[(__bridge id)kSecReturnData] = @YES;
    CFTypeRef result = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &result) != errSecSuccess)
        return nil;
    NSData *data = CFBridgingRelease(result);
    if (![data isKindOfClass:NSData.class] || !data.length)
        return nil;
    id item = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
    if (![item isKindOfClass:NSDictionary.class] || ![item[@"user"] isKindOfClass:NSString.class] ||
        ![item[@"user"] length] || ![item[@"name"] isKindOfClass:NSString.class])
        return nil;
    return item;
}
static BOOL YTWriteAccount(NSDictionary *item) {
    NSDictionary *key = YTAccountQuery();
    if (!item) {
        OSStatus status = SecItemDelete((__bridge CFDictionaryRef)key);
        return status == errSecSuccess || status == errSecItemNotFound;
    }
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:item
                                                              format:NSPropertyListBinaryFormat_v1_0
                                                             options:0
                                                               error:NULL];
    if (!data)
        return NO;
    NSDictionary *values = @{
        (__bridge id)kSecValueData : data,
        (__bridge id)kSecAttrAccessible : (__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    };
    OSStatus status = SecItemUpdate((__bridge CFDictionaryRef)key, (__bridge CFDictionaryRef)values);
    if (status != errSecItemNotFound)
        return status == errSecSuccess;
    NSMutableDictionary *add = key.mutableCopy;
    [add addEntriesFromDictionary:values];
    return SecItemAdd((__bridge CFDictionaryRef)add, NULL) == errSecSuccess;
}

#import "SigningInfo.h"
// Explicit diagnosis only. Do not display, persist, or transmit the account or signing data.
static NSString *YTExecutableDiagnostic(void) {
    NSString *unknown = @"无法读取安装包的 XML 权限，请在签名工具里核对最终权限。";
    NSURL *url = NSBundle.mainBundle.executableURL;
    NSData *file =
        url ? [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:NULL] : nil;
    size_t length = 0;
    const uint8_t *xml = YTEntitlementXML(file.bytes, file.length, &length);
    if (!xml)
        return unknown;
    NSData *data = [NSData dataWithBytes:xml length:length];
    id rights = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
    if (![rights isKindOfClass:NSDictionary.class])
        return unknown;
    id login = rights[@"com.apple.developer.applesignin"];
    if (![login isKindOfClass:NSArray.class] || ![login containsObject:@"Default"])
        return @"安装包签名的 XML 权限中缺少“通过 Apple 登录”，请检查重签时是否保留。";
    NSString *app = YTText(rights[@"application-identifier"]);
    NSString *suffix = [@"." stringByAppendingString:NSBundle.mainBundle.bundleIdentifier];
    if (app.length && ![app hasSuffix:suffix])
        return @"签名的 App ID 与当前应用不匹配，请检查重签时的标识。";
    return @"安装包签名的 XML 权限包含 Apple 登录。若仍失败，请检查开发者配置、网络和设备账户状态。";
}

static NSString *YTProfileDiagnostic(void) {
    NSString *identifier = NSBundle.mainBundle.bundleIdentifier;
    NSURL *profile = [NSBundle.mainBundle URLForResource:@"embedded" withExtension:@"mobileprovision"];
    NSData *blob = profile ? [NSData dataWithContentsOfURL:profile] : nil;
    NSString *unknown = @"无法读取描述文件中的 Apple 登录权限。请在签名工具核对 App ID 和最终签名。";
    if (!blob.length || blob.length > 8 * 1024 * 1024)
        return unknown;
    NSRange head = [blob rangeOfData:[@"<plist" dataUsingEncoding:NSUTF8StringEncoding]
                             options:0
                               range:NSMakeRange(0, blob.length)];
    if (head.location == NSNotFound)
        return unknown;
    NSRange tail = [blob rangeOfData:[@"</plist>" dataUsingEncoding:NSUTF8StringEncoding]
                             options:0
                               range:NSMakeRange(head.location, blob.length - head.location)];
    if (tail.location == NSNotFound)
        return unknown;
    NSData *xml = [blob subdataWithRange:NSMakeRange(head.location, NSMaxRange(tail) - head.location)];
    id object = [NSPropertyListSerialization propertyListWithData:xml options:0 format:NULL error:NULL];
    if (![object isKindOfClass:NSDictionary.class] ||
        ![object[@"Entitlements"] isKindOfClass:NSDictionary.class])
        return unknown;
    NSDictionary *rights = object[@"Entitlements"];
    NSDate *expiry = object[@"ExpirationDate"];
    if ([expiry isKindOfClass:NSDate.class] && expiry.timeIntervalSinceNow < 0)
        return @"描述文件已过期，请使用有效的描述文件重新签名。";
    id login = rights[@"com.apple.developer.applesignin"];
    if (![login isKindOfClass:NSArray.class] || ![login containsObject:@"Default"])
        return @"当前描述文件未包含“通过 Apple 登录”权限。请使用已开通这项能力的明确 App ID "
               @"和匹配的描述文件重新签名。";
    NSString *app = YTText(rights[@"application-identifier"]);
    NSRange separator = [app rangeOfString:@"."];
    if (!app.length || separator.location == NSNotFound ||
        ![[app substringFromIndex:NSMaxRange(separator)] isEqualToString:identifier])
        return @"描述文件中的 App ID 与安装包标识不一致，请核对签名配置。";
    return @"描述文件声明了登录权限，App ID 与应用匹配。";
}

@interface YTAccountSheet : UITableViewController <ASAuthorizationControllerDelegate,
                                                   ASAuthorizationControllerPresentationContextProviding>
@property(nonatomic, copy) void (^change)(NSString *name);
@property(nonatomic, copy) void (^action)(NSInteger index);
@end

@implementation YTAccountSheet {
    ASAuthorizationController *_authorization;
    NSDictionary *_identity;
    NSInteger _revision;
    UILabel *_name, *_note;
    NSString *_lastError;
    UIButton *_logout, *_diagnostic;
    ASAuthorizationAppleIDButton *_login;
    UIImageView *_image;
    BOOL _validating;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"个人资料";
    _lastError = [NSUserDefaults.standardUserDefaults stringForKey:@"yt.apple.lastResult"];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                      target:self
                                                      action:@selector(ytDone)];
    UIView *head = [[UIView alloc] initWithFrame:Box(0, 0, self.view.bounds.size.width, 278)];
    _image = [[UIImageView alloc] init];
    _image.contentMode = UIViewContentModeScaleAspectFit;
    [head addSubview:_image];
    _name = Label(head, CGRectZero, @"", 21, YES);
    _note = Label(head, CGRectZero, @"", 13, NO);
    _name.textAlignment = _note.textAlignment = NSTextAlignmentCenter;
    _note.numberOfLines = 3;
    _login = [ASAuthorizationAppleIDButton
        buttonWithType:ASAuthorizationAppleIDButtonTypeSignIn
                 style:self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark
                           ? ASAuthorizationAppleIDButtonStyleWhite
                           : ASAuthorizationAppleIDButtonStyleBlack];
    _login.cornerRadius = 23;
    [_login addTarget:self action:@selector(ytSignIn) forControlEvents:UIControlEventTouchUpInside];
    [head addSubview:_login];
    _logout = Button(head, CGRectZero, @"退出登录", nil, 0, self, @selector(ytSignOut));
    _logout.tintColor = UIColor.systemRedColor;
    _diagnostic = Button(head, CGRectZero, @"Apple 登录诊断", nil, 0, self, @selector(ytDiagnosis));
    _diagnostic.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    self.tableView.tableHeaderView = head;
    [NSNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(ytRevoked:)
               name:ASAuthorizationAppleIDProviderCredentialRevokedNotification
             object:nil];
    [self ytRestore];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.tableView.tableHeaderView.bounds.size.width, b = MAX(0, MIN(w - 64, 330));
    _image.frame = Box((w - 72) / 2, 6, 72, 72);
    _name.frame = Box(18, 84, w - 36, 30);
    _note.frame = Box(24, 114, w - 48, 56);
    _diagnostic.frame = Box(18, 228, w - 36, 44);
    _login.frame = _logout.frame = Box((w - b) / 2, 178, b, 47);
}
- (void)ytUpdate:(NSString *)note {
    BOOL signedIn = _identity != nil;
    _name.text = signedIn ? _identity[@"name"] : @"沿途地图";
    _image.image = Symbol(signedIn ? @"person.crop.circle.fill" : @"person.crop.circle", 63);
    _image.tintColor = signedIn ? UIColor.systemBlueColor : UIColor.secondaryLabelColor;
    _note.text = note
                     ?: (signedIn ? @"已使用 Apple 账户登录。地点和记录保存在本机。"
                                  : @"可使用 Apple 账户登录，也可以直接使用地图。");
    _diagnostic.enabled = !_authorization;
    _login.hidden = signedIn;
    _login.enabled = !_authorization && !_validating;
    _logout.hidden = !signedIn;
    if (_change)
        _change(_identity[@"name"]);
}
- (void)ytRestore {
    NSDictionary *saved = YTReadAccount();
    if (!saved) {
        [self ytUpdate:nil];
        return;
    }
    _validating = YES;
    NSInteger version = ++_revision;
    [self ytUpdate:@"正在确认登录状态…"];
    [self performSelector:@selector(ytRestoreTimedOut) withObject:nil afterDelay:12];
    __weak YTAccountSheet *owner = self;
    [[[ASAuthorizationAppleIDProvider alloc] init]
        getCredentialStateForUserID:saved[@"user"]
                         completion:^(ASAuthorizationAppleIDProviderCredentialState state, NSError *error) {
                             dispatch_async(dispatch_get_main_queue(), ^{
                                 YTAccountSheet *vc = owner;
                                 if (!vc || vc->_revision != version)
                                     return;
                                 [NSObject
                                     cancelPreviousPerformRequestsWithTarget:vc
                                                                    selector:@selector(ytRestoreTimedOut)
                                                                      object:nil];
                                 vc->_validating = NO;
                                 if (!error &&
                                     state == ASAuthorizationAppleIDProviderCredentialAuthorized) {
                                     vc->_identity = saved;
                                     [vc ytUpdate:nil];
                                 } else if (!error &&
                                            state != ASAuthorizationAppleIDProviderCredentialAuthorized) {
                                     [vc ytSignOut];
                                 } else
                                     [vc ytUpdate:@"无法确认登录状态，请稍后重试。"];
                             });
                         }];
}
- (void)ytRestoreTimedOut {
    if (!_validating)
        return;
    ++_revision;
    _validating = NO;
    [self ytUpdate:@"Apple 状态查询超时，可重新登录。"];
}
- (void)ytSaveLoginIssue:(NSString *)issue {
    _lastError = issue;
    if (issue.length)
        [NSUserDefaults.standardUserDefaults setObject:issue forKey:@"yt.apple.lastResult"];
    else
        [NSUserDefaults.standardUserDefaults removeObjectForKey:@"yt.apple.lastResult"];
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isBeingDismissed || self.navigationController.isBeingDismissed) {
        ++_revision;
        [NSObject cancelPreviousPerformRequestsWithTarget:self];
    }
}
- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
}
- (void)ytDone {
    [self dismissViewControllerAnimated:YES completion:nil];
}
- (void)ytRevoked:(NSNotification *)notification {
    __weak YTAccountSheet *owner = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [owner ytSignOut];
    });
}
- (void)ytSignOut {
    ++_revision;
    _validating = NO;
    _identity = nil;
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"yt.restoreProfile"];
    BOOL cleared = YTWriteAccount(nil);
    [self ytUpdate:cleared ? nil : @"未能移除本机记录，请检查钥匙串权限。"];
}
- (void)ytSignIn {
    if (_authorization || _validating || !self.view.window || _identity)
        return;
    ++_revision;
    ASAuthorizationAppleIDRequest *request = [[[ASAuthorizationAppleIDProvider alloc] init] createRequest];
    // No name or email is required for a local account.
    // Leave requestedScopes at its system default (nil).
    _authorization = [[ASAuthorizationController alloc] initWithAuthorizationRequests:@[ request ]];
    _authorization.delegate = self;
    _authorization.presentationContextProvider = self;
    self.navigationController.modalInPresentation = YES;
    self.navigationItem.rightBarButtonItem.enabled = NO;
    [self ytUpdate:@"等待 Apple 确认…"];
    [self performSelector:@selector(ytAuthTimeout:) withObject:_authorization afterDelay:90];
    [_authorization performRequests];
}
- (ASPresentationAnchor)presentationAnchorForAuthorizationController:
    (ASAuthorizationController *)controller {
    return self.view.window;
}
- (void)authorizationController:(ASAuthorizationController *)controller
    didCompleteWithAuthorization:(ASAuthorization *)result {
    if (controller != _authorization)
        return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(ytAuthTimeout:)
                                               object:controller];
    self.navigationController.modalInPresentation = NO;
    self.navigationItem.rightBarButtonItem.enabled = YES;
    _authorization = nil;
    ASAuthorizationAppleIDCredential *credential = (ASAuthorizationAppleIDCredential *)result.credential;
    if (![credential isKindOfClass:ASAuthorizationAppleIDCredential.class] || !credential.user.length) {
        [self ytSaveLoginIssue:@"Apple 未返回有效凭据"];
        [self ytUpdate:@"Apple 未返回有效账户，请重新登录。"];
        return;
    }
    NSString *name =
        credential.fullName
            ? [NSPersonNameComponentsFormatter
                  localizedStringFromPersonNameComponents:credential.fullName
                                                    style:NSPersonNameComponentsFormatterStyleDefault
                                                  options:0]
            : nil;
    NSDictionary *saved = YTReadAccount();
    if (!name.length && [saved[@"user"] isEqualToString:credential.user])
        name = saved[@"name"];
    _identity = @{@"user" : credential.user, @"name" : name.length ? name : @"Apple 账户"};
    [self ytSaveLoginIssue:nil];
    BOOL stored = YTWriteAccount(_identity);
    [NSUserDefaults.standardUserDefaults setBool:stored forKey:@"yt.restoreProfile"];
    [self ytUpdate:stored ? nil : @"已登录，钥匙串不可用，本次登录仅在此页面有效。"];
}
- (void)authorizationController:(ASAuthorizationController *)controller
           didCompleteWithError:(NSError *)error {
    if (controller != _authorization)
        return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(ytAuthTimeout:)
                                               object:controller];
    self.navigationController.modalInPresentation = NO;
    self.navigationItem.rightBarButtonItem.enabled = YES;
    _authorization = nil;
    BOOL cancel = [error.domain isEqualToString:ASAuthorizationErrorDomain] &&
                  error.code == ASAuthorizationErrorCanceled;
    NSString *status = [NSString stringWithFormat:@"%@ · %ld", error.domain ?: @"Apple", (long)error.code];
    NSError *cause = error.userInfo[NSUnderlyingErrorKey];
    if ([cause isKindOfClass:NSError.class])
        status = [status stringByAppendingFormat:@"\n%@ · %ld", cause.domain, (long)cause.code];
    [self ytSaveLoginIssue:status];
    [self ytUpdate:cancel ? @"登录已关闭。如果系统提示注册未完成，请点下方登录诊断。"
                          : [NSString stringWithFormat:@"登录未完成（%ld），请查看下方登录诊断。",
                                                       (long)error.code]];
}
- (void)ytAuthTimeout:(ASAuthorizationController *)controller {
    if (controller != _authorization || !controller)
        return;
    _authorization = nil;
    [controller cancel];
    self.navigationController.modalInPresentation = NO;
    self.navigationItem.rightBarButtonItem.enabled = YES;
    [self ytSaveLoginIssue:@"等待授权超时"];
    [self ytUpdate:@"授权超时，可重新登录或查看登录诊断。"];
}
- (void)ytDiagnosis {
    if (self.presentedViewController)
        return;
    NSString *message =
        [NSString stringWithFormat:@"%@\n%@\n\n%@\n\n%@", NSBundle.mainBundle.bundleIdentifier,
                                   _lastError ?: @"尚未收到系统错误码", YTProfileDiagnostic(),
                                   YTExecutableDiagnostic()];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Apple 登录诊断"
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return 2;
}
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return 2;
}
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    NSInteger index = path.section * 2 + path.row;
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                                   reuseIdentifier:nil];
    UIListContentConfiguration *content = cell.defaultContentConfiguration;
    content.text = @[ @"设置家", @"设置公司", @"位置与权限", @"清除搜索记录" ][index];
    content.image = Symbol(@[ @"house.fill", @"briefcase.fill", @"location.fill", @"trash" ][index], 17);
    content.imageProperties.tintColor = index == 3 ? UIColor.systemRedColor : UIColor.systemBlueColor;
    if (index == 3)
        content.textProperties.color = UIColor.systemRedColor;
    else
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.contentConfiguration = content;
    return cell;
}
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    NSInteger index = path.section * 2 + path.row;
    if (index == 3) {
        if (self.presentedViewController)
            return;
        UIAlertController *confirm =
            [UIAlertController alertControllerWithTitle:@"清除本机搜索记录？"
                                                message:@"家、公司和收藏将保留。"
                                         preferredStyle:UIAlertControllerStyleAlert];
        [confirm addAction:[UIAlertAction actionWithTitle:@"取消"
                                                    style:UIAlertActionStyleCancel
                                                  handler:nil]];
        __weak YTAccountSheet *owner = self;
        [confirm addAction:[UIAlertAction actionWithTitle:@"清除"
                                                    style:UIAlertActionStyleDestructive
                                                  handler:^(UIAlertAction *a) {
                                                      YTAccountSheet *vc = owner;
                                                      if (vc && vc.action)
                                                          vc.action(3);
                                                  }]];
        [self presentViewController:confirm animated:YES completion:nil];
        return;
    }
    void (^done)(NSInteger) = self.action;
    [self dismissViewControllerAnimated:YES
                             completion:^{
                                 if (done)
                                     done(index);
                             }];
}
@end
