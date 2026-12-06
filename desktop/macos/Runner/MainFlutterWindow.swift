import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    self.title = "RelateVerify — Archives Transatlantiques & Gemma 4 E2B Edge AI"
    self.minSize = NSSize(width: 980, height: 680)

    if let screenFrame = NSScreen.main?.visibleFrame {
      let width = min(CGFloat(1360), screenFrame.width * 0.92)
      let height = min(CGFloat(860), screenFrame.height * 0.90)
      let originX = screenFrame.origin.x + (screenFrame.width - width) / 2.0
      let originY = screenFrame.origin.y + (screenFrame.height - height) / 2.0
      self.setFrame(NSRect(x: originX, y: originY, width: width, height: height), display: true)
    } else {
      self.setFrame(NSRect(x: 80, y: 80, width: 1360, height: 860), display: true)
    }

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
