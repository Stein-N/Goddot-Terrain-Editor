#include "oberflaeche.h"

#include <godot_cpp/core/class_db.hpp>

#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

using namespace godot;

static NSString *als_nsstring(const String &p_text) {
	const CharString utf8 = p_text.utf8();
	return [NSString stringWithUTF8String:utf8.get_data()] ?: @"";
}

// Kritzeln haelt Striche mit dem Pencil zurueck, um zu pruefen, ob sie Handschrift sind. Hier wird gemalt, nicht geschrieben.
static void ohne_kritzeln(UIView *p_ansicht) {
	for (id<UIInteraction> i in [p_ansicht.interactions copy]) {
		if ([i isKindOfClass:[UIScribbleInteraction class]] || [i isKindOfClass:[UIIndirectScribbleInteraction class]]) {
			[p_ansicht removeInteraction:i];
		}
	}
	for (UIView *v in p_ansicht.subviews) {
		ohne_kritzeln(v);
	}
}

static UIViewController *oberster() {
	UIWindow *fenster = nil;
	for (UIScene *szene in UIApplication.sharedApplication.connectedScenes) {
		if (![szene isKindOfClass:[UIWindowScene class]]) {
			continue;
		}
		for (UIWindow *w in ((UIWindowScene *)szene).windows) {
			if (w.isKeyWindow || fenster == nil) {
				fenster = w;
			}
		}
	}
	UIViewController *oben = fenster.rootViewController;
	while (oben.presentedViewController != nil) {
		oben = oben.presentedViewController;
	}
	return oben;
}

#pragma mark - QR-Code

@interface TerrainScanner : UIViewController <AVCaptureMetadataOutputObjectsDelegate>
@property(nonatomic, copy) void (^gefunden)(NSString *text); // nil: abgebrochen
@property(nonatomic, strong) AVCaptureSession *sitzung;
@property(nonatomic, strong) AVCaptureVideoPreviewLayer *bild;
@end

@implementation TerrainScanner

- (void)viewDidLoad {
	[super viewDidLoad];
	self.view.backgroundColor = UIColor.blackColor;
	self.sitzung = [AVCaptureSession new];
	AVCaptureDevice *kamera = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
	AVCaptureDeviceInput *eingang = kamera ? [AVCaptureDeviceInput deviceInputWithDevice:kamera error:nil] : nil;
	AVCaptureMetadataOutput *ausgang = [AVCaptureMetadataOutput new];
	if (eingang && [self.sitzung canAddInput:eingang] && [self.sitzung canAddOutput:ausgang]) {
		[self.sitzung addInput:eingang];
		[self.sitzung addOutput:ausgang];
		if ([ausgang.availableMetadataObjectTypes containsObject:AVMetadataObjectTypeQRCode]) {
			ausgang.metadataObjectTypes = @[ AVMetadataObjectTypeQRCode ];
			[ausgang setMetadataObjectsDelegate:self queue:dispatch_get_main_queue()];
		}
	}
	self.bild = [AVCaptureVideoPreviewLayer layerWithSession:self.sitzung];
	self.bild.videoGravity = AVLayerVideoGravityResizeAspectFill;
	[self.view.layer addSublayer:self.bild];

	UIButton *zu = [UIButton buttonWithType:UIButtonTypeSystem];
	[zu setTitle:@"Abbrechen" forState:UIControlStateNormal];
	[zu setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
	zu.titleLabel.font = [UIFont boldSystemFontOfSize:18];
	zu.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
	zu.layer.cornerRadius = 12;
	zu.translatesAutoresizingMaskIntoConstraints = NO;
	[zu addTarget:self action:@selector(brichAb) forControlEvents:UIControlEventTouchUpInside];
	[self.view addSubview:zu];
	[NSLayoutConstraint activateConstraints:@[
		[zu.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
		[zu.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-24],
		[zu.widthAnchor constraintEqualToConstant:160],
		[zu.heightAnchor constraintEqualToConstant:50],
	]];
}

- (void)viewDidLayoutSubviews {
	[super viewDidLayoutSubviews];
	self.bild.frame = self.view.bounds;
	// Ein iPad liegt meist quer, das Kamerabild soll mitdrehen.
	AVCaptureConnection *verbindung = self.bild.connection;
	UIInterfaceOrientation lage = self.view.window.windowScene.interfaceOrientation;
	if (verbindung.isVideoOrientationSupported && lage != UIInterfaceOrientationUnknown) {
		verbindung.videoOrientation = (AVCaptureVideoOrientation)lage;
	}
}

- (void)viewDidAppear:(BOOL)animated {
	[super viewDidAppear:animated];
	AVCaptureSession *sitzung = self.sitzung;
	dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
		[sitzung startRunning]; // Haelt sonst das Bild an.
	});
}

- (void)viewWillDisappear:(BOOL)animated {
	[super viewWillDisappear:animated];
	AVCaptureSession *sitzung = self.sitzung;
	dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
		[sitzung stopRunning];
	});
}

- (void)beendeMit:(NSString *)text {
	void (^gefunden)(NSString *) = self.gefunden;
	self.gefunden = nil; // Die Kamera meldet denselben Code oft mehrmals.
	if (gefunden) {
		[self dismissViewControllerAnimated:YES completion:^{
			gefunden(text);
		}];
	}
}

- (void)brichAb {
	[self beendeMit:nil];
}

- (void)captureOutput:(AVCaptureOutput *)output didOutputMetadataObjects:(NSArray<__kindof AVMetadataObject *> *)objekte fromConnection:(AVCaptureConnection *)connection {
	for (AVMetadataObject *o in objekte) {
		if ([o isKindOfClass:[AVMetadataMachineReadableCodeObject class]]) {
			NSString *text = ((AVMetadataMachineReadableCodeObject *)o).stringValue;
			if (text.length > 0) {
				[self beendeMit:text];
				return;
			}
		}
	}
}

@end

#pragma mark - Bedienung

@interface TerrainAnsicht : NSObject <WKScriptMessageHandler, WKNavigationDelegate>
@property(nonatomic, strong) WKWebView *seite;
@property(nonatomic, strong) NSMutableArray<NSString *> *zeilen;
@property(nonatomic, strong) NSMutableArray<NSString *> *wartet; // JavaScript, bis die Seite steht.
@property(nonatomic, copy) NSString *html;
@property(nonatomic) BOOL bereit;
@end

@implementation TerrainAnsicht

- (instancetype)init {
	self = [super init];
	if (self) {
		_zeilen = [NSMutableArray new];
		_wartet = [NSMutableArray new];
	}
	return self;
}

- (void)starte:(NSString *)html {
	self.html = html;
	UIView *unten = oberster().view;
	WKWebViewConfiguration *k = [WKWebViewConfiguration new];
	[k.userContentController addScriptMessageHandler:self name:@"terrain"];
	WKWebView *seite = [[WKWebView alloc] initWithFrame:unten.bounds configuration:k];
	seite.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	seite.opaque = NO;
	seite.backgroundColor = UIColor.clearColor;
	seite.scrollView.backgroundColor = UIColor.clearColor;
	seite.scrollView.scrollEnabled = NO;
	seite.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever; // Die Seite achtet selbst auf Raender.
	seite.allowsLinkPreview = NO;
	seite.navigationDelegate = self;
#if defined(DEBUG_ENABLED)
	if (@available(iOS 16.4, *)) {
		seite.inspectable = YES;
	}
#endif
	[unten addSubview:seite];
	self.seite = seite;
	[seite loadHTMLString:html baseURL:nil];
}

- (void)fuehreAus:(NSString *)js {
	if (!self.bereit) {
		[self.wartet addObject:js];
		return;
	}
	[self.seite evaluateJavaScript:js completionHandler:^(id ergebnis, NSError *fehler) {
		// "undefined" zaehlt als Ergebnis, das sich nicht uebersetzen laesst. Das ist kein Fehler.
		if (fehler && fehler.code != WKErrorJavaScriptResultTypeIsUnsupported) {
			NSLog(@"Oberflaeche: %@ in %@", fehler.userInfo[@"WKJavaScriptExceptionMessage"] ?: fehler, [js substringToIndex:MIN((NSUInteger)80, js.length)]);
		}
	}];
}

- (NSString *)nimm {
	if (self.zeilen.count == 0) {
		return nil;
	}
	NSString *aus = [self.zeilen componentsJoinedByString:@"\n"];
	[self.zeilen removeAllObjects];
	return aus;
}

- (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)nachricht {
	if ([nachricht.body isKindOfClass:[NSString class]]) {
		[self.zeilen addObject:nachricht.body];
	}
}

- (void)webView:(WKWebView *)w didFinishNavigation:(WKNavigation *)n {
	self.bereit = YES;
	ohne_kritzeln(w);
	NSArray<NSString *> *liste = [self.wartet copy];
	[self.wartet removeAllObjects];
	for (NSString *js in liste) {
		[self fuehreAus:js];
	}
}

// Nichts in der Seite soll sie verlassen koennen.
- (void)webView:(WKWebView *)w decidePolicyForNavigationAction:(WKNavigationAction *)a decisionHandler:(void (^)(WKNavigationActionPolicy))entscheide {
	entscheide(a.navigationType == WKNavigationTypeOther ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
}

// iOS beendet den Prozess der Seite, wenn der Speicher knapp wird. Ohne sie waere die App nicht mehr zu bedienen.
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)w {
	self.bereit = NO;
	[self.zeilen addObject:@"a|neu_geladen|"];
	[w loadHTMLString:self.html baseURL:nil];
}

- (void)melde:(NSString *)text {
	NSData *json = [NSJSONSerialization dataWithJSONObject:@[ text ] options:0 error:nil];
	[self fuehreAus:[NSString stringWithFormat:@"terrainApp.fehler(...%@)", [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding]]];
}

- (void)scanne {
	[AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL darf) {
		dispatch_async(dispatch_get_main_queue(), ^{
			if (!darf) {
				[self melde:@"Die App darf die Kamera nicht benutzen. Erlaube es in den Einstellungen oder gib die Adresse von Hand ein."];
				return;
			}
			TerrainScanner *s = [TerrainScanner new];
			s.modalPresentationStyle = UIModalPresentationFullScreen;
			s.gefunden = ^(NSString *text) {
				if (text) {
					NSString *zeile = [[text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
					[self.zeilen addObject:[@"a|gescannt|" stringByAppendingString:zeile]];
				}
			};
			[oberster() presentViewController:s animated:YES completion:nil];
		});
	}];
}

- (void)teile:(NSString *)pfad {
	UIActivityViewController *blatt = [[UIActivityViewController alloc] initWithActivityItems:@[ [NSURL fileURLWithPath:pfad] ] applicationActivities:nil];
	// Auf dem iPad braucht das Blatt eine Stelle, an der es haengt.
	blatt.popoverPresentationController.sourceView = self.seite;
	blatt.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.seite.bounds), CGRectGetMidY(self.seite.bounds), 1, 1);
	blatt.popoverPresentationController.permittedArrowDirections = 0;
	[oberster() presentViewController:blatt animated:YES completion:nil];
}

- (void)raeumeAb {
	[self.seite.configuration.userContentController removeScriptMessageHandlerForName:@"terrain"];
	[self.seite removeFromSuperview];
	self.seite = nil;
}

@end

#pragma mark - Godot

#define ANSICHT ((__bridge TerrainAnsicht *)_innen)

TerrainOberflaeche::TerrainOberflaeche() {
	_innen = (__bridge_retained void *)[TerrainAnsicht new];
}

TerrainOberflaeche::~TerrainOberflaeche() {
	TerrainAnsicht *ansicht = (__bridge_transfer TerrainAnsicht *)_innen;
	_innen = nullptr;
	[ansicht raeumeAb];
}

void TerrainOberflaeche::starte(const String &p_html) {
	[ANSICHT starte:als_nsstring(p_html)];
}

void TerrainOberflaeche::fuehre_aus(const String &p_js) {
	[ANSICHT fuehreAus:als_nsstring(p_js)];
}

String TerrainOberflaeche::nimm() {
	NSString *zeilen = [ANSICHT nimm];
	return zeilen ? String::utf8(zeilen.UTF8String) : String();
}

void TerrainOberflaeche::scanne() {
	[ANSICHT scanne];
}

void TerrainOberflaeche::teile(const String &p_pfad) {
	[ANSICHT teile:als_nsstring(p_pfad)];
}

void TerrainOberflaeche::_bind_methods() {
	ClassDB::bind_method(D_METHOD("starte", "html"), &TerrainOberflaeche::starte);
	ClassDB::bind_method(D_METHOD("fuehre_aus", "js"), &TerrainOberflaeche::fuehre_aus);
	ClassDB::bind_method(D_METHOD("nimm"), &TerrainOberflaeche::nimm);
	ClassDB::bind_method(D_METHOD("scanne"), &TerrainOberflaeche::scanne);
	ClassDB::bind_method(D_METHOD("teile", "pfad"), &TerrainOberflaeche::teile);
}
