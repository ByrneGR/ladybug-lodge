import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    // A phone-shaped window (an iPhone 17's points), for benchmarking the
    // scene on Metal (docs/spike/baseline.md).
    var windowFrame = self.frame
    windowFrame.size = NSSize(width: 402, height: 874)
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
