#include "surface.h"

#include <godot_cpp/core/class_db.hpp>

#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

using namespace godot;

static NSString *to_nsstring(const String &p_text) {
	const CharString utf8 = p_text.utf8();
	return [NSString stringWithUTF8String:utf8.get_data()] ?: @"";
}

// Scribble holds pencil strokes back to check whether they are handwriting. Here people paint, they do not write.
static void disable_scribble(UIView *p_view) {
	for (id<UIInteraction> i in [p_view.interactions copy]) {
		if ([i isKindOfClass:[UIScribbleInteraction class]] || [i isKindOfClass:[UIIndirectScribbleInteraction class]]) {
			[p_view removeInteraction:i];
		}
	}
	for (UIView *v in p_view.subviews) {
		disable_scribble(v);
	}
}

static UIViewController *topmost_controller() {
	UIWindow *key_window = nil;
	for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
		if (![scene isKindOfClass:[UIWindowScene class]]) {
			continue;
		}
		for (UIWindow *w in ((UIWindowScene *)scene).windows) {
			if (w.isKeyWindow || key_window == nil) {
				key_window = w;
			}
		}
	}
	UIViewController *top = key_window.rootViewController;
	while (top.presentedViewController != nil) {
		top = top.presentedViewController;
	}
	return top;
}

#pragma mark - QR-Code

@interface TerrainScanner : UIViewController <AVCaptureMetadataOutputObjectsDelegate>
@property(nonatomic, copy) void (^on_found)(NSString *text); // nil: canceled
@property(nonatomic, strong) AVCaptureSession *capture_session;
@property(nonatomic, strong) AVCaptureVideoPreviewLayer *preview_layer;
@end

@implementation TerrainScanner

- (void)viewDidLoad {
	[super viewDidLoad];
	self.view.backgroundColor = UIColor.blackColor;
	self.capture_session = [AVCaptureSession new];
	AVCaptureDevice *camera = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
	AVCaptureDeviceInput *camera_input = camera ? [AVCaptureDeviceInput deviceInputWithDevice:camera error:nil] : nil;
	AVCaptureMetadataOutput *code_output = [AVCaptureMetadataOutput new];
	if (camera_input && [self.capture_session canAddInput:camera_input] && [self.capture_session canAddOutput:code_output]) {
		[self.capture_session addInput:camera_input];
		[self.capture_session addOutput:code_output];
		if ([code_output.availableMetadataObjectTypes containsObject:AVMetadataObjectTypeQRCode]) {
			code_output.metadataObjectTypes = @[ AVMetadataObjectTypeQRCode ];
			[code_output setMetadataObjectsDelegate:self queue:dispatch_get_main_queue()];
		}
	}
	self.preview_layer = [AVCaptureVideoPreviewLayer layerWithSession:self.capture_session];
	self.preview_layer.videoGravity = AVLayerVideoGravityResizeAspectFill;
	[self.view.layer addSublayer:self.preview_layer];

	UIButton *close_button = [UIButton buttonWithType:UIButtonTypeSystem];
	[close_button setTitle:@"Cancel" forState:UIControlStateNormal];
	[close_button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
	close_button.titleLabel.font = [UIFont boldSystemFontOfSize:18];
	close_button.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
	close_button.layer.cornerRadius = 12;
	close_button.translatesAutoresizingMaskIntoConstraints = NO;
	[close_button addTarget:self action:@selector(cancelScan) forControlEvents:UIControlEventTouchUpInside];
	[self.view addSubview:close_button];
	[NSLayoutConstraint activateConstraints:@[
		[close_button.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
		[close_button.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-24],
		[close_button.widthAnchor constraintEqualToConstant:160],
		[close_button.heightAnchor constraintEqualToConstant:50],
	]];
}

- (void)viewDidLayoutSubviews {
	[super viewDidLayoutSubviews];
	self.preview_layer.frame = self.view.bounds;
	// An iPad usually lies in landscape, the camera image should rotate along.
	AVCaptureConnection *video_connection = self.preview_layer.connection;
	UIInterfaceOrientation orientation = self.view.window.windowScene.interfaceOrientation;
	if (video_connection.isVideoOrientationSupported && orientation != UIInterfaceOrientationUnknown) {
		video_connection.videoOrientation = (AVCaptureVideoOrientation)orientation;
	}
}

- (void)viewDidAppear:(BOOL)animated {
	[super viewDidAppear:animated];
	AVCaptureSession *capture_session = self.capture_session;
	dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
		[capture_session startRunning]; // Would otherwise freeze the screen.
	});
}

- (void)viewWillDisappear:(BOOL)animated {
	[super viewWillDisappear:animated];
	AVCaptureSession *capture_session = self.capture_session;
	dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
		[capture_session stopRunning];
	});
}

- (void)finishWith:(NSString *)text {
	void (^on_found)(NSString *) = self.on_found;
	self.on_found = nil; // The camera often reports the same code several times.
	if (on_found) {
		[self dismissViewControllerAnimated:YES completion:^{
			on_found(text);
		}];
	}
}

- (void)cancelScan {
	[self finishWith:nil];
}

- (void)captureOutput:(AVCaptureOutput *)output didOutputMetadataObjects:(NSArray<__kindof AVMetadataObject *> *)codes fromConnection:(AVCaptureConnection *)connection {
	for (AVMetadataObject *o in codes) {
		if ([o isKindOfClass:[AVMetadataMachineReadableCodeObject class]]) {
			NSString *text = ((AVMetadataMachineReadableCodeObject *)o).stringValue;
			if (text.length > 0) {
				[self finishWith:text];
				return;
			}
		}
	}
}

@end

#pragma mark - Controls

@interface TerrainView : NSObject <WKScriptMessageHandler, WKNavigationDelegate>
@property(nonatomic, strong) WKWebView *page;
@property(nonatomic, strong) NSMutableArray<NSString *> *text_lines;
@property(nonatomic, strong) NSMutableArray<NSString *> *waiting; // JavaScript until the page is up.
@property(nonatomic, copy) NSString *html;
@property(nonatomic) BOOL page_ready;
@end

@implementation TerrainView

- (instancetype)init {
	self = [super init];
	if (self) {
		_text_lines = [NSMutableArray new];
		_waiting = [NSMutableArray new];
	}
	return self;
}

- (void)start_up:(NSString *)html {
	self.html = html;
	UIView *bottom_view = topmost_controller().view;
	WKWebViewConfiguration *k = [WKWebViewConfiguration new];
	[k.userContentController addScriptMessageHandler:self name:@"terrain"];
	WKWebView *page = [[WKWebView alloc] initWithFrame:bottom_view.bounds configuration:k];
	page.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	page.opaque = NO;
	page.backgroundColor = UIColor.clearColor;
	page.scrollView.backgroundColor = UIColor.clearColor;
	page.scrollView.scrollEnabled = NO;
	page.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever; // The page takes care of the insets itself.
	page.allowsLinkPreview = NO;
	page.navigationDelegate = self;
#if defined(DEBUG_ENABLED)
	if (@available(iOS 16.4, *)) {
		page.inspectable = YES;
	}
#endif
	[bottom_view addSubview:page];
	self.page = page;
	[page loadHTMLString:html baseURL:nil];
}

- (void)execute:(NSString *)js {
	if (!self.page_ready) {
		[self.waiting addObject:js];
		return;
	}
	[self.page evaluateJavaScript:js completionHandler:^(id result, NSError *error) {
		// "undefined" counts as a result that cannot be converted. That is not an error.
		if (error && error.code != WKErrorJavaScriptResultTypeIsUnsupported) {
			NSLog(@"Surface: %@ in %@", error.userInfo[@"WKJavaScriptExceptionMessage"] ?: error, [js substringToIndex:MIN((NSUInteger)80, js.length)]);
		}
	}];
}

- (NSString *)take {
	if (self.text_lines.count == 0) {
		return nil;
	}
	NSString *joined = [self.text_lines componentsJoinedByString:@"\n"];
	[self.text_lines removeAllObjects];
	return joined;
}

- (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)message {
	if ([message.body isKindOfClass:[NSString class]]) {
		[self.text_lines addObject:message.body];
	}
}

- (void)webView:(WKWebView *)w didFinishNavigation:(WKNavigation *)n {
	self.page_ready = YES;
	disable_scribble(w);
	NSArray<NSString *> *pending = [self.waiting copy];
	[self.waiting removeAllObjects];
	for (NSString *js in pending) {
		[self execute:js];
	}
}

// Nothing inside the page may navigate away from it.
- (void)webView:(WKWebView *)w decidePolicyForNavigationAction:(WKNavigationAction *)a decisionHandler:(void (^)(WKNavigationActionPolicy))decide {
	decide(a.navigationType == WKNavigationTypeOther ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
}

// iOS ends the process of the page when memory runs low. Without it the app could no longer be used.
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)w {
	self.page_ready = NO;
	[self.text_lines addObject:@"a|new_loaded|"];
	[w loadHTMLString:self.html baseURL:nil];
}

- (void)report:(NSString *)text {
	NSData *json = [NSJSONSerialization dataWithJSONObject:@[ text ] options:0 error:nil];
	[self execute:[NSString stringWithFormat:@"terrainApp.error(...%@)", [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding]]];
}

- (void)scan {
	[AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL allowed) {
		dispatch_async(dispatch_get_main_queue(), ^{
			if (!allowed) {
				[self report:@"The app is not allowed to use the camera. Allow it in the settings or enter the address by hand."];
				return;
			}
			TerrainScanner *s = [TerrainScanner new];
			s.modalPresentationStyle = UIModalPresentationFullScreen;
			s.on_found = ^(NSString *text) {
				if (text) {
					NSString *text_row = [[text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
					[self.text_lines addObject:[@"a|scanned|" stringByAppendingString:text_row]];
				}
			};
			[topmost_controller() presentViewController:s animated:YES completion:nil];
		});
	}];
}

- (void)share:(NSString *)path {
	UIActivityViewController *share_sheet = [[UIActivityViewController alloc] initWithActivityItems:@[ [NSURL fileURLWithPath:path] ] applicationActivities:nil];
	// On the iPad the sheet needs a place to hang from.
	share_sheet.popoverPresentationController.sourceView = self.page;
	share_sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.page.bounds), CGRectGetMidY(self.page.bounds), 1, 1);
	share_sheet.popoverPresentationController.permittedArrowDirections = 0;
	[topmost_controller() presentViewController:share_sheet animated:YES completion:nil];
}

- (void)cleanUp {
	[self.page.configuration.userContentController removeScriptMessageHandlerForName:@"terrain"];
	[self.page removeFromSuperview];
	self.page = nil;
}

@end

#pragma mark - Godot

#define VIEW ((__bridge TerrainView *)_inner)

TerrainSurface::TerrainSurface() {
	_inner = (__bridge_retained void *)[TerrainView new];
}

TerrainSurface::~TerrainSurface() {
	TerrainView *view = (__bridge_transfer TerrainView *)_inner;
	_inner = nullptr;
	[view cleanUp];
}

void TerrainSurface::start_up(const String &p_html) {
	[VIEW start_up:to_nsstring(p_html)];
}

void TerrainSurface::execute(const String &p_js) {
	[VIEW execute:to_nsstring(p_js)];
}

String TerrainSurface::take() {
	NSString *text_lines = [VIEW take];
	return text_lines ? String::utf8(text_lines.UTF8String) : String();
}

void TerrainSurface::scan() {
	[VIEW scan];
}

void TerrainSurface::share(const String &p_path) {
	[VIEW share:to_nsstring(p_path)];
}

void TerrainSurface::_bind_methods() {
	ClassDB::bind_method(D_METHOD("start_up", "html"), &TerrainSurface::start_up);
	ClassDB::bind_method(D_METHOD("execute", "js"), &TerrainSurface::execute);
	ClassDB::bind_method(D_METHOD("take"), &TerrainSurface::take);
	ClassDB::bind_method(D_METHOD("scan"), &TerrainSurface::scan);
	ClassDB::bind_method(D_METHOD("share", "path"), &TerrainSurface::share);
}
