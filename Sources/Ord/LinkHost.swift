import Cocoa
import ServiceManagement

// The app's side: answers the settings page.
@MainActor
final class LinkHost {
    private var tokens: [NSObjectProtocol] = []
    private var resume: DispatchWorkItem?

    init(changed: @escaping @MainActor () -> Void) {
        tokens = [
            AppLink.on("ask") { _ in Self.sendStatus() },
            AppLink.on("changed") { _ in
                MainActor.assumeIsolated { UserDefaults.standard.synchronize(); changed() }
                Self.sendStatus()
            },
            AppLink.on("login") { i in
                try? i["on"] as? Bool == true ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
                Self.sendStatus()
            },
            // While new keys are recorded, the current shortcuts stand still. They come back by themselves
            // after 20 seconds, so closing System Settings halfway can't leave them off.
            AppLink.on("pause") { [weak self] i in
                MainActor.assumeIsolated { self?.pause(i["on"] as? Bool == true) }
            },
            AppLink.on("quit") { _ in MainActor.assumeIsolated { NSApp.terminate(nil) } },
        ]
    }

    private func pause(_ on: Bool) {
        resume?.cancel(); resume = nil
        if Input.shared.paused != on { Input.shared.paused = on }
        guard on else { return }
        let w = DispatchWorkItem { Input.shared.paused = false }
        resume = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: w)
    }

    nonisolated private static func sendStatus() {
        AppLink.post("status", ["login": SMAppService.mainApp.status == .enabled, "taken": Input.shared.taken.map(\.rawValue)])
    }
}
