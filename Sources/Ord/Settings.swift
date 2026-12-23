import Cocoa
import SwiftUI
import Carbon

// All preferences live in UserDefaults; SettingsView edits the same keys with @AppStorage.
enum Pref {
    static let appID = "io.github.razgas.ord"
    // The page in System Settings is another process, so there Ord's preferences are opened by name.
    static let d: UserDefaults = Bundle.main.bundleIdentifier == appID ? .standard : UserDefaults(suiteName: appID) ?? .standard

    static let geminiKey = "geminiKey"
    static let geminiModel = "geminiModel"
    static let autoSpeak = "autoSpeak"
    static let threeFinger = "threeFinger"
    static let menuBarIcon = "menuBarIcon"
    static let learning = "learning"  // language code, e.g. "da"
    static let native = "native"      // language code, e.g. "en"
    static let extra = "extra"        // one more language every lookup is also translated into, e.g. "fa"; "" = none

    static let defaultModel = "gemini-3.5-flash-lite"

    static func register() {
        UserDefaults.standard.register(defaults: [
            geminiModel: defaultModel, autoSpeak: true, threeFinger: true, menuBarIcon: true, learning: "da", native: "en",
        ])
        // Version 0.1 had one setting for all three shortcuts.
        if let old = d.string(forKey: "shortcuts") {
            for (a, key) in [(ShortcutAction.voice, "A"), (.screenshot, "S"), (.selection, "D")] {
                let code = [ "A": 0, "S": 1, "D": 2 ][key]!
                a.shortcut = old == "off" ? nil
                    : Shortcut(keyCode: code, old == "control+option" ? optionKey | controlKey : optionKey, key)
            }
            d.removeObject(forKey: "shortcuts")
        }
    }
}

struct SettingsView: View {
    @AppStorage(Provider.pref, store: Pref.d) private var provider = Provider.gemini
    @AppStorage(Pref.autoSpeak, store: Pref.d) private var autoSpeak = true
    @AppStorage(Pref.threeFinger, store: Pref.d) private var threeFinger = true
    @AppStorage(Pref.menuBarIcon, store: Pref.d) private var menuBarIcon = true
    @AppStorage(Pref.learning, store: Pref.d) private var learning = "da"
    @AppStorage(Pref.native, store: Pref.d) private var native = "en"
    @AppStorage(Pref.extra, store: Pref.d) private var extra = ""
    @AppStorage(DeepL.keyPref, store: Pref.d) private var deeplKey = ""
    @AppStorage(Service.deepl.prefKey, store: Pref.d) private var deeplOn = false
    @ObservedObject private var app = AppStatus.shared
    @State var tab = 0
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    // Shown inside System Settings, so it must work at that page's narrow width and in a process that is not the app.
    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) { Text("General").tag(0); Text("Services").tag(1); Text("Shortcuts").tag(2) }
                .pickerStyle(.segmented).labelsHidden().frame(width: 300).padding(.top, 12)
            if !app.running {
                HStack { Text("Ord isn't running."); Button("Start Ord") { app.openApp() } }.padding(.top, 10)
            }
            switch tab {
            case 0: general
            case 1: services
            default: shortcuts
            }
        }
        .scrollContentBackground(.hidden)
        .onReceive(timer) { _ in app.refresh() }
    }

    private var general: some View {
        Form {
            Section {
                languagePicker("I'm learning", $learning)
                languagePicker("My language", $native)
                Picker("Also translate into", selection: $extra) {
                    Text("None").tag("")
                    Divider()
                    ForEach(Language.all) { Text($0.name).tag($0.code) }
                }
            } header: {
                Text("Languages")
            } footer: {
                Text("Ord translates both ways and works out by itself which language you typed. "
                     + "With another language chosen, every lookup also shows a translation into it.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .onChange(of: learning) { old, new in if new == native { native = old } }
            .onChange(of: native) { old, new in if new == learning { learning = old } }

            Section("General") {
                Toggle("Read words and short sentences aloud", isOn: $autoSpeak)
                Toggle("Open at login", isOn: Binding(get: { app.login }, set: { AppLink.post("login", ["on": $0]) }))
                    .disabled(!app.running)
                Toggle(isOn: $menuBarIcon) {
                    Text("Show icon in the menu bar")
                    Text("These settings stay here in System Settings.")
                }
            }

            Section { Button("Quit Ord") { AppLink.post("quit") }.disabled(!app.running) }
        }
        .formStyle(.grouped)
    }

    private var services: some View {
        Form {
            Section {
                Picker("Explanations by", selection: $provider) {
                    ForEach(Provider.allCases) { Text($0.name).tag($0) }
                }
                AIKeyFields(provider: provider).id(provider)
            } header: {
                Text("AI")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(provider.keyHint).foregroundStyle(.secondary)
                    Link("Get an API key", destination: provider.keyPage)
                }
                .font(.footnote)
            }

            Section {
                ForEach(Service.allCases) { ServiceToggle(service: $0) }
                if deeplOn {
                    SecureField("DeepL API key", text: $deeplKey)
                }
            } header: {
                Text("Services")
            } footer: {
                if deeplOn {
                    Link("Get a free DeepL API key", destination: URL(string: "https://www.deepl.com/pro-api")!)
                        .font(.footnote)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var shortcuts: some View {
        Form {
            Section {
                ForEach(ShortcutAction.allCases, id: \.self) { a in
                    LabeledContent(a.title) { ShortcutField(action: a) }
                }
                Toggle("Three-finger click translates the word under the pointer", isOn: $threeFinger)
            } header: {
                Text("Shortcuts")
            } footer: {
                Text("Click a shortcut, then press the new keys. Esc cancels, ⌫ removes it.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func languagePicker(_ title: String, _ value: Binding<String>) -> some View {
        Picker(title, selection: value) {
            ForEach(Language.all) { Text($0.name).tag($0.code) }
        }
    }
}

struct ServiceToggle: View {
    let service: Service
    @AppStorage private var on: Bool

    init(service: Service) {
        self.service = service
        _on = AppStorage(wrappedValue: service.defaultOn, service.prefKey, store: Pref.d)
    }

    var body: some View {
        Toggle(isOn: $on) {
            Text(service.name)
            Text(service.detail)
        }
    }
}

final class SettingsWindow {
    static let shared = SettingsWindow()
    private var window: NSWindow?

    // The page in System Settings; a window of our own only when that page is not installed.
    func show() {
        let pane = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/PreferencePanes/Ord.prefPane")
        if FileManager.default.fileExists(atPath: pane.path) { NSWorkspace.shared.open(pane); return }
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView().frame(width: 520, height: 500)))
            w.title = "Ord Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

// The key and model for one AI. The models come from the provider for the key that is entered, so the
// list is always current. Without a key, or when the list can't be fetched, the model name can be typed.
struct AIKeyFields: View {
    let provider: Provider
    @AppStorage private var key: String
    @AppStorage private var model: String
    @State private var models: [AI.Model] = []
    @State private var failed = false

    init(provider: Provider) {
        self.provider = provider
        _key = AppStorage(wrappedValue: "", provider.keyPref, store: Pref.d)
        _model = AppStorage(wrappedValue: provider.defaultModel, provider.modelPref, store: Pref.d)
    }

    var body: some View {
        SecureField("\(provider.name) API key", text: $key)
        Group {
            if failed || key.isEmpty {
                TextField("Model", text: $model)
            } else {
                Picker("Model", selection: $model) {
                    ForEach(models, id: \.id) { m in
                        Text(m.id == provider.defaultModel ? "\(m.name) (default)" : m.name).tag(m.id)
                    }
                    if !models.contains(where: { $0.id == model }) { Text(model).tag(model) }  // still loading, or not listed
                }
            }
        }
        .task(id: key) {
            let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !k.isEmpty else { return }
            try? await Task.sleep(nanoseconds: 400_000_000)  // wait until the key is typed or pasted completely
            do { models = try await AI.models(provider, key: k); failed = models.isEmpty }
            catch { if !Task.isCancelled { failed = true } }
        }
    }
}
