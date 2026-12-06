#import "BottomSheetPortalHostComponentView.h"

#import "../common/cpp/react/renderer/components/ReactNativeBottomSheetSpec/ComponentDescriptors.h"

#import <React/RCTFabricComponentsPlugins.h>
#import <React/RCTMountingTransactionObserving.h>

using namespace facebook::react;

// Reuse one state per open sheet; dragging does not allocate per-frame boxes.
@interface BottomSheetBackgroundState : NSObject
@property (nonatomic) CGFloat progress;
@property (nonatomic) CGFloat scale;
@end

@implementation BottomSheetBackgroundState
@end

// VoiceOver honors `accessibilityViewIsModal` only on a window-level view, not
// on one nested in the React Native hierarchy like this host, so what the top
// sheet covers is hidden instead: the host's siblings and the portals below the
// top sheet's, marked `accessibilityElementsHidden` while a sheet is modal, then
// given back their own value. Re-checking after every mount covers views Fabric
// mounts, removes, or reorders meanwhile.
@interface BottomSheetPortalHostComponentView () <RCTMountingTransactionObserving>
@end

@implementation BottomSheetPortalHostComponentView {
  NSHashTable<UIView *> *_modalSheets;
  // The views this host hid. Each one was visible before.
  NSHashTable<UIView *> *_hiddenViews;
  NSMapTable<UIView *, BottomSheetBackgroundState *> *_backgroundStates;
  __weak UIView *_backgroundView;
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:frame]) {
    const auto &defaultProps = BottomSheetPortalHostViewShadowNode::defaultSharedProps();
    _props = defaultProps;
    _modalSheets = [NSHashTable weakObjectsHashTable];
    _hiddenViews = [NSHashTable weakObjectsHashTable];
    _backgroundStates = [NSMapTable weakToStrongObjectsMapTable];
  }
  return self;
}

+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<BottomSheetPortalHostViewComponentDescriptor>();
}

- (void)setSheet:(UIView *)sheet isModal:(BOOL)isModal
{
  if (isModal == [_modalSheets containsObject:sheet]) {
    return;
  }
  if (isModal) {
    [_modalSheets addObject:sheet];
  } else {
    [_modalSheets removeObject:sheet];
  }
  [self updateHiddenViews];
}

- (void)didMoveToWindow
{
  [super didMoveToWindow];
  [self updateHiddenViews];
  [self updateBackground];
}

- (void)mountingTransactionDidMount:(const MountingTransaction &)transaction
               withSurfaceTelemetry:(const SurfaceTelemetry &)surfaceTelemetry
{
  [self updateHiddenViews];
  [self updateBackground];
}

- (void)setSheet:(UIView *)sheet backgroundProgress:(CGFloat)progress scale:(CGFloat)scale
{
  progress = MIN(1, MAX(0, progress));
  BottomSheetBackgroundState *state = [_backgroundStates objectForKey:sheet];
  if ((state == nil && progress == 0) || (state != nil && state.progress == progress && state.scale == scale)) {
    return;
  }
  if (progress > 0) {
    if (state == nil) {
      state = [BottomSheetBackgroundState new];
      [_backgroundStates setObject:state forKey:sheet];
    }
    state.progress = progress;
    state.scale = scale;
  } else {
    [_backgroundStates removeObjectForKey:sheet];
  }
  [self updateBackground];
}

- (void)restoreBackground
{
  // These frames are private to the provider and carry no consumer transforms.
  _backgroundView.layer.transform = CATransform3DIdentity;
  _backgroundView.layer.cornerRadius = 0;
  _backgroundView.layer.masksToBounds = NO;
  _backgroundView = nil;
}

- (void)updateBackground
{
  if (_backgroundStates.count == 0 && _backgroundView == nil) {
    return;
  }
  CGFloat progress = 0;
  CGFloat scale = 1;
  UIView *background = self.superview.subviews.firstObject;
  CGFloat width = background.bounds.size.width;
  CGFloat defaultShrink = width > 0 ? 2 * MIN(10, width * 0.075) / width : 0;
  if (self.window != nil && width > 0 && !UIAccessibilityIsReduceMotionEnabled()) {
    CGFloat defaultScale = 1 - defaultShrink;
    for (BottomSheetBackgroundState *state in _backgroundStates.objectEnumerator) {
      progress = MAX(progress, state.progress);
      CGFloat target = state.scale > 0 ? MIN(1, state.scale) : defaultScale;
      scale = MIN(scale, 1 - (1 - target) * state.progress);
    }
  }
  if (background == self || background.bounds.size.width > background.bounds.size.height) {
    progress = 0;
  }
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  if (_backgroundView != background || progress == 0) {
    [self restoreBackground];
  }
  if (progress > 0 && background.bounds.size.width > 0) {
    if (_backgroundView == nil) {
      _backgroundView = background;
    }
    CGFloat top = self.safeAreaInsets.top + 10;
    // Keep near-identity scales near their original position. The default
    // shrink retains its full top inset; stronger scales do not add more drop.
    CGFloat topProgress = MIN(progress, (1 - scale) / defaultShrink);
    CATransform3D transform = CATransform3DMakeScale(scale, scale, 1);
    transform.m42 = top * topProgress - background.bounds.size.height * (1 - scale) / 2;
    // Layer transforms preserve Yoga geometry and avoid resizing the map.
    background.layer.transform = transform;
    background.layer.cornerRadius = 12 * progress;
    background.layer.cornerCurve = kCACornerCurveContinuous;
    background.layer.masksToBounds = YES;
  }
  [CATransaction commit];
}

- (void)updateHiddenViews
{
  NSMutableSet<UIView *> *covered = [NSMutableSet new];
  if (_modalSheets.count > 0 && self.window != nil) {
    // The screen behind the sheets.
    for (UIView *sibling in self.superview.subviews) {
      if (sibling != self) {
        [covered addObject:sibling];
      }
    }
    // The portals below the top modal sheet's. Portals are ordered by when their
    // sheet opened, so the last one holding a modal sheet is on top.
    UIView *topPortal = [self topModalPortal];
    for (UIView *portal in self.subviews) {
      if (portal != topPortal) {
        [covered addObject:portal];
      }
    }
  }
  for (UIView *view in _hiddenViews.allObjects) {
    if (![covered containsObject:view]) {
      [_hiddenViews removeObject:view];
      view.accessibilityElementsHidden = NO;
    }
  }
  for (UIView *view in covered) {
    if (!view.accessibilityElementsHidden) {
      view.accessibilityElementsHidden = YES;
      [_hiddenViews addObject:view];
    }
  }
}

/// The portal, a direct subview of this host, holding the topmost modal sheet.
- (nullable UIView *)topModalPortal
{
  UIView *topPortal = nil;
  NSUInteger topIndex = 0;
  for (UIView *sheet in _modalSheets) {
    UIView *portal = sheet;
    while (portal != nil && portal.superview != self) {
      portal = portal.superview;
    }
    if (portal == nil) {
      continue;
    }
    NSUInteger index = [self.subviews indexOfObject:portal];
    if (topPortal == nil || index > topIndex) {
      topPortal = portal;
      topIndex = index;
    }
  }
  return topPortal;
}

- (void)prepareForRecycle
{
  [super prepareForRecycle];
  [_modalSheets removeAllObjects];
  [_backgroundStates removeAllObjects];
  [self updateBackground];
  [self updateHiddenViews];
}

- (void)dealloc
{
  [self restoreBackground];
}

@end

Class<RCTComponentViewProtocol> BottomSheetPortalHostViewCls(void)
{
  return BottomSheetPortalHostComponentView.class;
}
