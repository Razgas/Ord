import PreferencePanes
import SwiftUI

// Ord's page in System Settings. macOS loads it into a process of its own; Link.swift connects it to the app.
@objc(OrdSettingsPane) final class OrdSettingsPane: NSPreferencePane {
    override func loadMainView() -> NSView {
        let view = NSHostingView(rootView: SettingsView())
        view.sizingOptions = []
        view.frame = NSRect(x: 0, y: 0, width: 500, height: 560)  // fits the System Settings window at its normal size
        view.autoresizingMask = [.width, .height]
        mainView = view
        mainViewDidLoad()
        return view
    }
}
