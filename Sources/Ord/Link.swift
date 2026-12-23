import Cocoa
import ServiceManagement

// The settings page runs inside System Settings, in another process. It edits Ord's preferences itself and asks
// the running app for everything only the app can do. The messages carry no private data: never a key or a text.
enum AppLink {
    static func post(_ name: String, _ info: [String: Any] = [:]) {
        DistributedNotificationCenter.default().postNotificationName(.init("\(Pref.appID).\(name)"), object: nil,
                                                                     userInfo: info, deliverImmediately: true)
    }
    static func on(_ name: String, _ run: @escaping ([AnyHashable: Any]) -> Void) -> NSObjectProtocol {
        DistributedNotificationCenter.default().addObserver(forName: .init("\(Pref.appID).\(name)"), object: nil, queue: .main) {
            run($0.userInfo ?? [:])
        }
    }
}

// The settings page's side: what the app last said about itself.
final class AppStatus: ObservableObject {
    static let shared = AppStatus()
    @Published private(set) var running = true
    @Published private(set) var login = false
    @Published private(set) var taken: Set<ShortcutAction> = []  // shortcuts another app already owns
    private var tokens: [NSObjectProtocol] = []
    private var tellApp: DispatchWorkItem?

    private init() {
        tokens = [
            AppLink.on("status") { [weak self] i in
                guard let self else { return }
                let l = i["login"] as? Bool ?? false
                let t = Set((i["taken"] as? [String] ?? []).compactMap(ShortcutAction.init))
                if login != l { login = l }
                if taken != t { taken = t }
            },
            // Another process doesn't notice new preferences by itself, so tell the app once they are written.
            NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
                self?.tellApp?.cancel()
                let w = DispatchWorkItem { Pref.d.synchronize(); AppLink.post("changed") }
                self?.tellApp = w
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: w)
            },
        ]
        refresh()
    }

    func refresh() {
        let r = !NSRunningApplication.runningApplications(withBundleIdentifier: Pref.appID).isEmpty
        if running != r { running = r }
        if r { AppLink.post("ask") }
    }

    func openApp() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Pref.appID) else { NSSound.beep(); return }
        let c = NSWorkspace.OpenConfiguration()
        c.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: c)
    }
}
