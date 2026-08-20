import AppKit
import ServiceManagement

// MARK: - AppDelegate

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var popoverVC: PopoverViewController?   // strong ref — не даём ARC убить

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        setupPopover()
        NSApp.servicesProvider = self
        askForAutoLaunchIfNeeded()
    }

    private func askForAutoLaunchIfNeeded() {
        let key = "hasAskedForAutoLaunch"
        if !UserDefaults.standard.bool(forKey: key) {
            UserDefaults.standard.set(true, forKey: key)
            
            let alert = NSAlert()
            alert.messageText = "Launch at Startup?"
            alert.informativeText = "Would you like ankiHelper to automatically launch when you log in?"
            alert.alertStyle = .informational
            alert.addButton(withTitle: "Yes")
            alert.addButton(withTitle: "No")
            
            NSApp.activate(ignoringOtherApps: true)
            let response = alert.runModal()
            
            if response == .alertFirstButtonReturn {
                if #available(macOS 13.0, *) {
                    do {
                        try SMAppService.mainApp.register()
                        logToFile("Auto-launch registered successfully.")
                    } catch {
                        logToFile("Failed to register auto-launch: \(error)")
                    }
                }
            }
        }
    }

    // MARK: - Setup

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let btn = item.button {
            let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
            let img = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "ankiHelper")
            btn.image = img?.withSymbolConfiguration(cfg)
            btn.image?.isTemplate = true
            btn.title = "📋"
            btn.imagePosition = .imageLeft
            btn.toolTip  = "ankiHelper"
            btn.sendAction(on: [.leftMouseUp, .rightMouseUp])
            btn.action   = #selector(togglePopover)
            btn.target   = self
        }

        self.statusItem = item
    }

    private func setupPopover() {
        let vc = PopoverViewController()
        self.popoverVC = vc          // держим strong reference здесь

        let pop = NSPopover()
        pop.contentViewController = vc
        pop.contentSize           = NSSize(width: 360, height: 290)
        pop.behavior              = .applicationDefined
        pop.animates              = true
        pop.delegate              = self
        self.popover = pop

        // Даём VC возможность закрыть попап без responder chain
        vc.closeHandler = { [weak pop] in
            pop?.performClose(nil)
        }
    }

    // MARK: - NSPopoverDelegate

    func popoverDidClose(_ notification: Notification) {
        popoverVC?.popoverWillClose()
    }

    // MARK: - Toggle

    @objc private func togglePopover() {
        guard let btn = statusItem?.button else { return }
        guard let pop = popover else { return }

        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true

        if isRightClick {
            let menu = NSMenu()
            menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
            
            statusItem?.menu = menu
            btn.performClick(nil)
            statusItem?.menu = nil
            return
        }

        if pop.isShown {
            pop.performClose(nil)
        } else {
            // Убеждаемся что contentViewController на месте
            if pop.contentViewController == nil {
                pop.contentViewController = popoverVC
            }
            NSApp.activate(ignoringOtherApps: true)
            pop.show(relativeTo: btn.bounds, of: btn, preferredEdge: .minY)
            popoverVC?.focusTextView()
        }
    }

    @objc func handleAnkiAdd(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        guard let text = pboard.string(forType: .string), !text.isEmpty else {
            logToFile("handleAnkiAdd: no text in pasteboard")
            return
        }
        showPopover { vc in
            vc.handleWordTranslation(word: text)
        }
    }

    @objc func handleGrammarCheck(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        guard let text = pboard.string(forType: .string), !text.isEmpty else {
            logToFile("handleGrammarCheck: no text in pasteboard")
            return
        }
        showPopover { vc in
            vc.handleGrammarCheck(text: text)
        }
    }

    private func showPopover(_ configure: @escaping (PopoverViewController) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self,
                  let btn = self.statusItem?.button,
                  let pop = self.popover else { return }
            if pop.contentViewController == nil {
                pop.contentViewController = self.popoverVC
            }
            NSApp.activate(ignoringOtherApps: true)
            if !pop.isShown {
                pop.show(relativeTo: btn.bounds, of: btn, preferredEdge: .minY)
            }
            if let vc = self.popoverVC { configure(vc) }
        }
    }
}

// MARK: - Entry Point

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let delegate = AppDelegate()
app.delegate = delegate
app.run()
