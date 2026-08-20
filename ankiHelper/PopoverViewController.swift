import AppKit

// MARK: - State

private enum PopoverState {
    case idle
    case loading(word: String)
    case ready(word: String, translation: String, contextTranslation: String?)
    case adding
    case grammarLoading
    case grammarDone(errorsFound: Int, cardsAdded: Int, textCorrected: String)
}

// MARK: - PopoverViewController

public final class PopoverViewController: NSViewController {

    // MARK: - State
    private var state: PopoverState = .idle { didSet { applyState() } }

    // MARK: - Injected
    /// Set by AppDelegate after both the VC and NSPopover are created.
    public var closeHandler: (() -> Void)?

    private var pendingWord = ""
    private var pendingTranslation: String?
    private var pendingContextTranslation: String?
    private var statusTimer: Timer?

    // MARK: - Title bar
    private let titleLbl   = NSTextField(labelWithString: "ankiHelper")
    private let closeBtn   = NSButton()
    private let settingsBtn = NSButton()
    private let syncBtn    = NSButton()
    private let topDivider = NSBox()

    // MARK: - Content area
    private let idleLbl        = NSTextField(labelWithString: "Services → Add to Anki\nServices → Check Grammar")
    private let wordLbl        = NSTextField(labelWithString: "")
    private let translationLbl = NSTextField(labelWithString: "")
    private let grammarLine1   = NSTextField(labelWithString: "")
    private let grammarLine2   = NSTextField(labelWithString: "")
    private let spinner        = NSProgressIndicator()
    private let addBtn         = NSButton()
    private let flashLbl       = NSTextField(labelWithString: "")

    // MARK: - Settings
    private let botDivider    = NSBox()
    private let serverUrlLbl  = NSTextField(labelWithString: "Server:")
    private let serverUrlField = NSTextField()
    private let apiKeyLbl     = NSTextField(labelWithString: "Key:")
    private let apiKeyField   = KeyboardSecureTextField()
    private let saveTestBtn   = NSButton()

    // MARK: - Lifecycle

    public override func loadView() {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 290))
        container.widthAnchor.constraint(equalToConstant: 360).isActive = true
        view = container
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        setupAll()
        applyState()
    }

    // MARK: - Setup

    private func setupAll() {
        setupTitleBar()
        setupContentArea()
        setupSettings()
        layoutAll()
    }

    private func setupTitleBar() {
        titleLbl.font = .systemFont(ofSize: 12, weight: .semibold)
        titleLbl.textColor = .tertiaryLabelColor
        titleLbl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLbl)

        closeBtn.bezelStyle = .circular
        closeBtn.controlSize = .mini
        closeBtn.isBordered = false
        closeBtn.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Close")
        closeBtn.contentTintColor = .tertiaryLabelColor
        closeBtn.target = self
        closeBtn.action = #selector(cancelAction)
        closeBtn.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(closeBtn)

        settingsBtn.bezelStyle = .circular
        settingsBtn.controlSize = .mini
        settingsBtn.isBordered = false
        settingsBtn.image = NSImage(systemSymbolName: "gearshape.fill", accessibilityDescription: "Settings")
        settingsBtn.contentTintColor = .tertiaryLabelColor
        settingsBtn.target = self
        settingsBtn.action = #selector(toggleSettings)
        settingsBtn.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(settingsBtn)

        syncBtn.bezelStyle = .circular
        syncBtn.controlSize = .mini
        syncBtn.isBordered = false
        syncBtn.image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: "Sync Anki")
        syncBtn.contentTintColor = .tertiaryLabelColor
        syncBtn.target = self
        syncBtn.action = #selector(syncAnkiAction)
        syncBtn.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(syncBtn)

        topDivider.boxType = .separator
        topDivider.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topDivider)
    }

    private func setupContentArea() {
        // Idle hint
        idleLbl.font = .systemFont(ofSize: 13)
        idleLbl.textColor = .secondaryLabelColor
        idleLbl.alignment = .center
        idleLbl.maximumNumberOfLines = 2
        idleLbl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(idleLbl)

        // Word (large)
        wordLbl.font = .systemFont(ofSize: 26, weight: .bold)
        wordLbl.textColor = .labelColor
        wordLbl.cell?.wraps = true
        wordLbl.lineBreakMode = .byWordWrapping
        wordLbl.maximumNumberOfLines = 4
        wordLbl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(wordLbl)

        // Translation
        translationLbl.font = .systemFont(ofSize: 18, weight: .regular)
        translationLbl.textColor = .systemBlue
        translationLbl.cell?.wraps = true
        translationLbl.lineBreakMode = .byWordWrapping
        translationLbl.maximumNumberOfLines = 6
        translationLbl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(translationLbl)

        // Spinner
        spinner.style = .spinning
        spinner.controlSize = .regular
        spinner.isIndeterminate = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)

        // Add to Anki button — keyEquivalent="\r" даёт системный синий цвет
        addBtn.title = "Add to Anki"
        addBtn.bezelStyle = .rounded
        addBtn.controlSize = .large
        addBtn.font = .systemFont(ofSize: 15, weight: .semibold)
        addBtn.keyEquivalent = "\r"
        addBtn.target = self
        addBtn.action = #selector(addToAnkiAction)
        addBtn.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(addBtn)

        // Grammar result labels
        grammarLine1.font = .systemFont(ofSize: 20, weight: .semibold)
        grammarLine1.textColor = .labelColor
        grammarLine1.alignment = .center
        grammarLine1.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(grammarLine1)

        grammarLine2.font = .systemFont(ofSize: 14, weight: .regular)
        grammarLine2.textColor = .secondaryLabelColor
        grammarLine2.alignment = .center
        grammarLine2.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(grammarLine2)

        // Flash / status
        flashLbl.font = .systemFont(ofSize: 11, weight: .medium)
        flashLbl.textColor = .secondaryLabelColor
        flashLbl.alignment = .center
        flashLbl.alphaValue = 0
        flashLbl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(flashLbl)
    }

    private func setupSettings() {
        botDivider.boxType = .separator
        botDivider.translatesAutoresizingMaskIntoConstraints = false
        botDivider.isHidden = true
        view.addSubview(botDivider)

        for (lbl, text) in [(serverUrlLbl, "Server:"), (apiKeyLbl, "Key:")] {
            lbl.font = .systemFont(ofSize: 10)
            lbl.textColor = .tertiaryLabelColor
            (lbl as NSTextField).stringValue = text
            lbl.translatesAutoresizingMaskIntoConstraints = false
            lbl.isHidden = true
            view.addSubview(lbl)
        }

        serverUrlField.placeholderString = "https://your-server.com"
        serverUrlField.stringValue = UserDefaults.standard.string(forKey: "AnkiServerURL") ?? ""
        serverUrlField.font = .systemFont(ofSize: 11)
        serverUrlField.delegate = self
        serverUrlField.translatesAutoresizingMaskIntoConstraints = false
        serverUrlField.isHidden = true
        view.addSubview(serverUrlField)

        apiKeyField.placeholderString = "API Key"
        apiKeyField.stringValue = UserDefaults.standard.string(forKey: "AnkiAPIKey") ?? ""
        apiKeyField.font = .systemFont(ofSize: 11)
        apiKeyField.delegate = self
        apiKeyField.translatesAutoresizingMaskIntoConstraints = false
        apiKeyField.isHidden = true
        view.addSubview(apiKeyField)

        saveTestBtn.title = "Save"
        saveTestBtn.bezelStyle = .rounded
        saveTestBtn.controlSize = .small
        saveTestBtn.target = self
        saveTestBtn.action = #selector(saveAndTestAction)
        saveTestBtn.translatesAutoresizingMaskIntoConstraints = false
        saveTestBtn.isHidden = true
        view.addSubview(saveTestBtn)
    }

    private func layoutAll() {
        let p: CGFloat = 16

        NSLayoutConstraint.activate([
            // ── Title bar ──────────────────────────────────────────
            titleLbl.topAnchor.constraint(equalTo: view.topAnchor, constant: 10),
            titleLbl.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            closeBtn.centerYAnchor.constraint(equalTo: titleLbl.centerYAnchor),
            closeBtn.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            closeBtn.widthAnchor.constraint(equalToConstant: 16),
            closeBtn.heightAnchor.constraint(equalToConstant: 16),

            settingsBtn.centerYAnchor.constraint(equalTo: titleLbl.centerYAnchor),
            settingsBtn.trailingAnchor.constraint(equalTo: closeBtn.leadingAnchor, constant: -8),
            settingsBtn.widthAnchor.constraint(equalToConstant: 16),
            settingsBtn.heightAnchor.constraint(equalToConstant: 16),

            syncBtn.centerYAnchor.constraint(equalTo: titleLbl.centerYAnchor),
            syncBtn.trailingAnchor.constraint(equalTo: settingsBtn.leadingAnchor, constant: -8),
            syncBtn.widthAnchor.constraint(equalToConstant: 16),
            syncBtn.heightAnchor.constraint(equalToConstant: 16),

            topDivider.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 8),
            topDivider.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topDivider.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            // ── Content ────────────────────────────────────────────
            // Idle label — centred in content zone
            idleLbl.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            idleLbl.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -36),

            // Spinner — centred while loading
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -36),

            // Word label — top of content area
            wordLbl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: p),
            wordLbl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -p),
            wordLbl.topAnchor.constraint(equalTo: topDivider.bottomAnchor, constant: 22),

            // Translation — below word
            translationLbl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: p),
            translationLbl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -p),
            translationLbl.topAnchor.constraint(equalTo: wordLbl.bottomAnchor, constant: 4),

            // Grammar result — centred
            grammarLine1.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            grammarLine1.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -42),
            grammarLine1.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: p),
            grammarLine1.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -p),

            grammarLine2.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            grammarLine2.topAnchor.constraint(equalTo: grammarLine1.bottomAnchor, constant: 6),
            grammarLine2.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: p),
            grammarLine2.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -p),

            // Flash label — above button
            flashLbl.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            flashLbl.bottomAnchor.constraint(equalTo: addBtn.topAnchor, constant: -6),

            // Add to Anki button — full width, pinned above bottom section
            addBtn.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: p),
            addBtn.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -p),
            addBtn.bottomAnchor.constraint(equalTo: botDivider.topAnchor, constant: -12),
            addBtn.heightAnchor.constraint(equalToConstant: 40),

            // ── Bottom divider ─────────────────────────────────────
            botDivider.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            botDivider.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            botDivider.bottomAnchor.constraint(equalTo: serverUrlField.topAnchor, constant: -6),

            // ── Settings row 1: Server URL ─────────────────────────
            serverUrlLbl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: p),
            serverUrlLbl.centerYAnchor.constraint(equalTo: serverUrlField.centerYAnchor),

            serverUrlField.leadingAnchor.constraint(equalTo: serverUrlLbl.trailingAnchor, constant: 4),
            serverUrlField.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -p),
            serverUrlField.bottomAnchor.constraint(equalTo: apiKeyField.topAnchor, constant: -4),

            // ── Settings row 2: API Key ────────────────────────────
            apiKeyLbl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: p),
            apiKeyLbl.centerYAnchor.constraint(equalTo: apiKeyField.centerYAnchor),

            apiKeyField.leadingAnchor.constraint(equalTo: apiKeyLbl.trailingAnchor, constant: 4),
            apiKeyField.trailingAnchor.constraint(equalTo: saveTestBtn.leadingAnchor, constant: -8),
            apiKeyField.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -10),

            saveTestBtn.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -p),
            saveTestBtn.centerYAnchor.constraint(equalTo: apiKeyField.centerYAnchor),
        ])
    }

    // MARK: - State machine

    private func adjustFontFor(text: String, isTranslation: Bool = false) -> NSFont {
        let length = text.count
        let size: CGFloat
        if isTranslation {
            if length < 20 { size = 18 }
            else if length < 50 { size = 16 }
            else if length < 100 { size = 14 }
            else { size = 12 }
            return .systemFont(ofSize: size, weight: .regular)
        } else {
            if length < 15 { size = 26 }
            else if length < 30 { size = 22 }
            else if length < 60 { size = 18 }
            else { size = 14 }
            return .systemFont(ofSize: size, weight: .bold)
        }
    }

    private func applyState() {
        switch state {
        case .idle:
            idleLbl.isHidden        = false
            wordLbl.isHidden        = true
            translationLbl.isHidden = true
            grammarLine1.isHidden   = true
            grammarLine2.isHidden   = true
            spinner.stopAnimation(nil)
            spinner.isHidden        = true
            addBtn.isHidden         = true
            addBtn.isEnabled        = true
            wordLbl.textColor       = .labelColor

        case .loading(let word):
            idleLbl.isHidden        = true
            grammarLine1.isHidden   = true
            grammarLine2.isHidden   = true
            wordLbl.stringValue     = word
            wordLbl.font            = adjustFontFor(text: word)
            wordLbl.textColor       = .labelColor
            wordLbl.isHidden        = false
            translationLbl.isHidden = true
            spinner.isHidden        = false
            spinner.startAnimation(nil)
            addBtn.isHidden         = true

        case .ready(let word, let translation, _):
            idleLbl.isHidden        = true
            grammarLine1.isHidden   = true
            grammarLine2.isHidden   = true
            wordLbl.stringValue     = word
            wordLbl.font            = adjustFontFor(text: word)
            wordLbl.textColor       = .labelColor
            wordLbl.isHidden        = false
            translationLbl.stringValue = translation
            translationLbl.font        = adjustFontFor(text: translation, isTranslation: true)
            translationLbl.isHidden = false
            spinner.stopAnimation(nil)
            spinner.isHidden        = true
            addBtn.isHidden         = false
            addBtn.isEnabled        = true
            addBtn.title            = "Add to Anki"

        case .adding:
            addBtn.isEnabled        = false
            addBtn.title            = "Adding…"

        case .grammarLoading:
            idleLbl.isHidden        = true
            wordLbl.isHidden        = true
            translationLbl.isHidden = true
            grammarLine1.isHidden   = true
            grammarLine2.isHidden   = true
            addBtn.isHidden         = true
            spinner.isHidden        = false
            spinner.startAnimation(nil)

        case .grammarDone(let errors, let cards, _):
            spinner.stopAnimation(nil)
            spinner.isHidden        = true
            idleLbl.isHidden        = true
            wordLbl.isHidden        = true
            translationLbl.isHidden = true
            addBtn.isHidden         = true
            grammarLine1.isHidden   = false
            grammarLine2.isHidden   = false

            if errors == 0 {
                grammarLine1.stringValue = "✓ No errors found"
                grammarLine1.textColor   = .systemGreen
            } else {
                grammarLine1.stringValue = "\(errors) error\(errors == 1 ? "" : "s") found"
                grammarLine1.textColor   = .labelColor
            }
            grammarLine2.stringValue = cards == 0
                ? "No cards added"
                : "\(cards) card\(cards == 1 ? "" : "s") added to Anki ✓"
            grammarLine2.textColor = cards > 0 ? .systemGreen : .secondaryLabelColor
        }
    }

    // MARK: - Public API

    /// Called from AppDelegate when user invokes "Add to Anki" from Services menu.
    public func handleWordTranslation(word: String) {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        pendingWord = trimmed
        pendingTranslation = nil
        pendingContextTranslation = nil
        state = .loading(word: trimmed)

        Task { [weak self] in
            guard let self else { return }
            do {
                let client = makeClient()
                logToFile("[translateWord] POST \(savedBaseURL)/translate for '\(trimmed)'")
                let result = try await client.translateWord(text: trimmed, context: nil)
                DispatchQueue.main.async {
                    self.pendingTranslation = result.translation
                    self.pendingContextTranslation = result.contextTranslation
                    logToFile("[translate] success: '\(result.translation)' for '\(trimmed)'")
                    self.state = .ready(
                        word: trimmed,
                        translation: result.translation,
                        contextTranslation: result.contextTranslation
                    )
                }
            } catch {
                logToFile("Translation failed: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    self.flash("✗ \(error.localizedDescription)", ok: false)
                    self.state = .idle
                }
            }
        }
    }

    /// Called from AppDelegate when user invokes "Check Grammar" from Services menu.
    public func handleGrammarCheck(text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        state = .grammarLoading

        Task { [weak self] in
            guard let self else { return }
            do {
                let client = makeClient()
                logToFile("[grammarCheck] POST \(savedBaseURL)/grammar")
                let result = try await client.checkGrammar(text: trimmed, sourceURL: nil)
                logToFile("[grammarCheck] \(result.errorsFound) error(s), \(result.cardsAdded) card(s)")
                
                if result.cardsAdded > 0 {
                    let syncService = LocalAnkiSyncService()
                    if await syncService.isAnkiRunning() {
                        _ = try? await syncService.syncBuffer(apiKey: self.savedApiKey, baseURL: self.savedBaseURL)
                    }
                }
                
                DispatchQueue.main.async {
                    self.state = .grammarDone(
                        errorsFound: result.errorsFound,
                        cardsAdded: result.cardsAdded,
                        textCorrected: result.textCorrected
                    )
                }
            } catch {
                logToFile("Grammar check failed: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    self.flash("✗ \(error.localizedDescription)", ok: false)
                    self.state = .idle
                }
            }
        }
    }

    /// Called from AppDelegate (NSPopoverDelegate) when popover closes.
    public func popoverWillClose() {
        resetState()
    }

    /// Close the popover and reset state.
    @objc func cancelAction() {
        closeHandler?()
    }

    @objc private func toggleSettings() {
        let isHidden = !botDivider.isHidden
        botDivider.isHidden = isHidden
        serverUrlLbl.isHidden = isHidden
        serverUrlField.isHidden = isHidden
        apiKeyLbl.isHidden = isHidden
        apiKeyField.isHidden = isHidden
        saveTestBtn.isHidden = isHidden
    }

    @objc private func syncAnkiAction() {
        Task { [weak self] in
            guard let self else { return }
            let syncService = LocalAnkiSyncService()
            let isAnkiRunning = await syncService.isAnkiRunning()
            if !isAnkiRunning {
                DispatchQueue.main.async { self.flash("✗ Anki is closed!", ok: false) }
                return
            }
            
            do {
                let (synced, total) = try await syncService.syncBuffer(apiKey: self.savedApiKey, baseURL: self.savedBaseURL)
                DispatchQueue.main.async {
                    if synced > 0 {
                        self.flash("✓ Synced \(synced) card(s)", ok: true)
                    } else if total > 0 {
                        self.flash("✗ Sync error (check Anki)", ok: false)
                    } else {
                        self.flash("✓ Buffer is empty", ok: true)
                    }
                }
            } catch {
                DispatchQueue.main.async { self.flash("✗ Sync failed", ok: false) }
            }
        }
    }

    @objc private func saveAndTestAction() {
        view.window?.makeFirstResponder(nil)
        
        UserDefaults.standard.set(serverUrlField.stringValue, forKey: "AnkiServerURL")
        UserDefaults.standard.set(apiKeyField.stringValue, forKey: "AnkiAPIKey")

        saveTestBtn.isEnabled = false
        saveTestBtn.title = "Checking…"

        Task { [weak self] in
            guard let self else { return }
            do {
                let client = makeClient()
                _ = try await client.translateWord(text: "test", context: nil)
                DispatchQueue.main.async {
                    self.flash("✓ Saved & Checked!", ok: true)
                    self.saveTestBtn.isEnabled = true
                    self.saveTestBtn.title = "Save"
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                        if !self.botDivider.isHidden {
                            self.toggleSettings()
                        }
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.flash("✗ Error: Check Key/URL", ok: false)
                    self.saveTestBtn.isEnabled = true
                    self.saveTestBtn.title = "Save"
                }
            }
        }
    }

    /// Called from AppDelegate when popover opens via menu bar icon.
    public func focusTextView() {}

    // MARK: - Actions

    @objc private func addToAnkiAction() {
        logToFile("[addToAnki] button tapped, pendingWord='\(pendingWord)'")
        guard !pendingWord.isEmpty else {
            logToFile("[addToAnki] pendingWord is empty — aborting")
            return
        }
        state = .adding

        let word = pendingWord
        let translation = pendingTranslation
        let contextTranslation = pendingContextTranslation

        Task { [weak self] in
            guard let self else { return }
            do {
                let client = makeClient()
                _ = try await client.addCard(
                    word: word,
                    translation: translation,
                    context: nil,
                    contextTranslation: contextTranslation,
                    sourceURL: nil
                )
                logToFile("Successfully added card to cloud: \(word)")
                
                let syncService = LocalAnkiSyncService()
                let isAnkiRunning = await syncService.isAnkiRunning()
                
                if isAnkiRunning {
                    let (synced, _) = try await syncService.syncBuffer(apiKey: self.savedApiKey, baseURL: self.savedBaseURL)
                    DispatchQueue.main.async {
                        if synced > 0 {
                            self.flash("✓ Added & Synced!", ok: true)
                        } else {
                            self.flash("✓ Added to cloud", ok: true)
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { self.cancelAction() }
                    }
                } else {
                    DispatchQueue.main.async {
                        self.flash("Saved to cloud (Anki closed)", ok: true)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { self.cancelAction() }
                    }
                }
            } catch {
                logToFile("Failed to add card: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    self.flash("✗ \(error.localizedDescription)", ok: false)
                    // Restore ready state so user can retry
                    self.state = .ready(
                        word: word,
                        translation: translation ?? "",
                        contextTranslation: contextTranslation
                    )
                }
            }
        }
    }

    // MARK: - Reset

    public func resetState() {
        pendingWord = ""
        pendingTranslation = nil
        pendingContextTranslation = nil
        state = .idle
    }

    // MARK: - Helpers

    private var savedApiKey: String {
        UserDefaults.standard.string(forKey: "AnkiAPIKey") ?? ""
    }

    private var savedBaseURL: String {
        let v = UserDefaults.standard.string(forKey: "AnkiServerURL") ?? ""
        return v.isEmpty ? "http://localhost:5005" : v
    }

    private func makeClient() -> AnkiClient {
        AnkiClient(apiKey: savedApiKey, baseURL: savedBaseURL)
    }

    private func flash(_ msg: String, ok: Bool) {
        statusTimer?.invalidate()
        flashLbl.stringValue = msg
        flashLbl.textColor = ok ? .systemGreen : .systemRed
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            self.flashLbl.animator().alphaValue = 1
        }
        statusTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.3
                self?.flashLbl.animator().alphaValue = 0
            }
        }
    }
}

// MARK: - NSTextFieldDelegate

extension PopoverViewController: NSTextFieldDelegate {
    public func controlTextDidChange(_ obj: Notification) { saveField(obj) }
    public func controlTextDidEndEditing(_ obj: Notification) { saveField(obj) }

    private func saveField(_ obj: Notification) {
        guard let f = obj.object as? NSTextField else { return }
        if f === apiKeyField {
            UserDefaults.standard.set(f.stringValue, forKey: "AnkiAPIKey")
        } else if f === serverUrlField {
            UserDefaults.standard.set(f.stringValue, forKey: "AnkiServerURL")
        }
    }
}

// MARK: - KeyboardSecureTextField

public final class KeyboardSecureTextField: NSSecureTextField {
    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "x": if NSApp.sendAction(#selector(NSText.cut(_:)),       to: nil, from: self) { return true }
            case "c": if NSApp.sendAction(#selector(NSText.copy(_:)),      to: nil, from: self) { return true }
            case "v": if NSApp.sendAction(#selector(NSText.paste(_:)),     to: nil, from: self) { return true }
            case "a": if NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: self) { return true }
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}
