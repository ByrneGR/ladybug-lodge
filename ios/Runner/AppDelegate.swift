import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // Tells debug builds whether they're in the Simulator (lib/dev_simulator.dart).
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DevSimulator") {
      FlutterMethodChannel(name: "little_critters/dev", binaryMessenger: registrar.messenger())
        .setMethodCallHandler { call, result in
          guard call.method == "isSimulator" else {
            result(FlutterMethodNotImplemented)
            return
          }
          #if targetEnvironment(simulator)
            result(true)
          #else
            result(false)
          #endif
        }
    }
  }
}
