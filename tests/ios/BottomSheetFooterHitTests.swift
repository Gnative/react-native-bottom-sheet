import UIKit

/// Mirrors the React slot's pointerEvents="box-none" without requiring Fabric.
private final class BoxNoneView: UIView {
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let target = super.hitTest(point, with: event)
    return target === self ? nil : target
  }
}

@main
struct BottomSheetFooterHitTests {
  @MainActor static func main() {
    let host = BottomSheetHostingView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
    host.sheetContainer.frame = host.bounds
    host.detentSpecs = [400, 800].map {
      DetentSpec(position: $0, programmatic: false, insets: DetentInsets())
    }

    let content = UIScrollView(frame: host.bounds)
    content.alwaysBounceVertical = true
    let contentButton = UIButton(frame: CGRect(x: 20, y: 20, width: 100, height: 60))
    content.addSubview(contentButton)
    host.mountChildComponentView(content, atIndex: 0)

    // Fabric puts the footer above regular content because it has zIndex: 1.
    let slot = BoxNoneView(frame: host.bounds)
    let footerButton = UIButton(frame: CGRect(x: 20, y: 720, width: 100, height: 80))
    slot.addSubview(footerButton)
    host.mountBottomAnchoredContentView(slot, atIndex: 1)

    for scaleContent in [false, true] {
      host.scaleContent = scaleContent
      for translation: CGFloat in [0, 400] {
        host.setSheetTranslation(translation)
        let buttonPoint = CGPoint(x: 40, y: translation + 40)
        let listPoint = CGPoint(x: 200, y: translation + 200)
        let footerPoint = CGPoint(x: 40, y: 760)

        for settling in [false, true, false] {
          host.activeSpring = settling
            ? CriticalSpring(from: translation, target: translation, v0: 0, omega: 1,
                             startTime: CACurrentMediaTime(), duration: 1)
            : nil
          precondition(host.hitTest(buttonPoint, with: nil) === contentButton,
                       "The footer viewport must pass touches through to content buttons")
          precondition(host.hitTest(listPoint, with: nil) === content,
                       "The footer viewport must pass touches through to scrollable content")
          precondition(host.hitTest(footerPoint, with: nil) === footerButton,
                       "The footer must remain interactive above the content")
          let chain = host.scrollableAncestorChain(containing: host.convert(listPoint, to: host.sheetContainer))
          precondition(chain.first?.scrollView === content,
                       "Scroll coordination must find the same content while settled and settling")
        }
      }
    }

    host.activeSpring = nil
    host.setSheetTranslation(400)
    footerButton.isHidden = true
    precondition(host.hitTest(CGPoint(x: 40, y: 760), with: nil) === content)
    footerButton.isHidden = false
    host.bottomAnchorTopInsets = [350, 350]
    host.setSheetTranslation(400)
    precondition(host.hitTest(CGPoint(x: 40, y: 730), with: nil) === content,
                 "The slot must not receive touches outside its clipped viewport")
    precondition(host.hitTest(CGPoint(x: 40, y: 760), with: nil) === footerButton)
    precondition(host.hitTest(CGPoint(x: 40, y: 200), with: nil) == nil)
  }
}
