// TokenTach for Mac: a menu bar app that shows the same dashboard as the Claude artifact.
//
// The dashboard is index.html, bundled in the app and loaded in a web view. Instead of Claude's desktop API, the page
// talks to this file through a small bridge with four operations, and nothing else:
//   get       an HTTP GET to a server address (http or https only), for /metrics and model lists
//   lmsStart  run LM Studio's `lms log stream` directly (no shell), streaming its output to the page
//   lmsKill   stop that stream
//   tray      set the menu bar title, icon, tooltip and menu
//   show      open the dashboard window
// The app also calls the page's tick() every second, so monitoring keeps running while the window is closed.

import AppKit
import WebKit

let scheme = "tokentach"

// MARK: - The page

func pageURL() -> URL? {
    if let env = ProcessInfo.processInfo.environment["TOKENTACH_PAGE"] { return URL(fileURLWithPath: env) }
    if let u = Bundle.main.url(forResource: "index", withExtension: "html") { return u }
    // `swift run` from mac/: look upward from the executable for the repo's index.html.
    var dir = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
    for _ in 0..<8 {
        let candidate = dir.appendingPathComponent("index.html")
        if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        dir = dir.deletingLastPathComponent()
    }
    return nil
}

/// Serves the bundled page as tokentach://app/index.html, so the page has a stable origin and its saved settings
/// (server choice and address, kept in localStorage) persist between launches.
final class PageScheme: NSObject, WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let file = pageURL(), let data = try? Data(contentsOf: file) else {
            task.didFailWithError(NSError(domain: "TokenTach", code: 404)); return
        }
        let response = URLResponse(url: task.request.url!, mimeType: "text/html", expectedContentLength: data.count,
                                   textEncodingName: "utf-8")
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

/// A JavaScript string literal for any text.
func jsString(_ s: String) -> String {
    let data = (try? JSONSerialization.data(withJSONObject: [s])) ?? Data("[\"\"]".utf8)
    return String(String(decoding: data, as: UTF8.self).dropFirst().dropLast())
}

// MARK: - App

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, WKScriptMessageHandlerWithReply {
    var window: NSWindow!
    var web: WKWebView!
    var status: NSStatusItem!
    var tick: Timer?
    var activity: NSObjectProtocol?
    var lms: [Int: Process] = [:]
    var nextId = 0
    let session = URLSession(configuration: .ephemeral)

    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.accessory)
        buildMainMenu()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.title = "TokenTach"
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Open dashboard", action: #selector(showWindow), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit TokenTach", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        menu.items.first?.target = self
        status.menu = menu

        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(PageScheme(), forURLScheme: scheme)
        config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "tokentach")
        web = WKWebView(frame: NSRect(x: 0, y: 0, width: 460, height: 760), configuration: config)
        if #available(macOS 13.3, *) { web.isInspectable = true }

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 760),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "TokenTach"
        window.contentView = web
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setFrameAutosaveName("TokenTachDashboard")
        if !window.setFrameUsingName("TokenTachDashboard") { window.center() }

        if pageURL() == nil {
            web.loadHTMLString("<p style='font:15px system-ui;padding:24px'>TokenTach could not find its page (index.html).</p>",
                               baseURL: nil)
        } else {
            web.load(URLRequest(url: URL(string: "\(scheme)://app/index.html")!))
        }

        // Keep the one-second tick on time while the app sits in the menu bar with its window closed.
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep],
                                                         reason: "Monitoring the local inference server")
        tick = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.web.evaluateJavaScript("window.__tokentach && window.__tokentach.tick && window.__tokentach.tick()")
        }
        showWindow()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ note: Notification) {
        lms.values.forEach { $0.terminate() }
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow(); return true
    }

    // The app shows in the Dock only while its window is open; otherwise it lives in the menu bar.
    @objc func showWindow() {
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        NSApp.setActivationPolicy(.accessory)
        return false
    }

    func buildMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        appMenu.addItem(NSMenuItem(title: "Quit TokenTach", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: "Edit")
        edit.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = edit
        NSApp.mainMenu = main
    }

    // MARK: Bridge

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard let body = message.body as? [String: Any], let op = body["op"] as? String else {
            replyHandler(nil, "bad message"); return
        }
        switch op {
        case "get":
            httpGet(body["url"] as? String ?? "", timeout: (body["timeout"] as? NSNumber)?.doubleValue ?? 2, reply: replyHandler)
        case "lmsStart":
            replyHandler(startLms(), nil)
        case "lmsKill":
            if let id = (body["id"] as? NSNumber)?.intValue { lms[id]?.terminate() }
            replyHandler(true, nil)
        case "tray":
            setTray(body); replyHandler(true, nil)
        case "show":
            showWindow(); replyHandler(true, nil)
        default:
            replyHandler(nil, "unknown operation")
        }
    }

    /// GET only, http or https only, no user names or passwords in the address; at most 8 MB of the reply is kept.
    func httpGet(_ text: String, timeout: Double, reply: @escaping (Any?, String?) -> Void) {
        guard let url = URL(string: text), let s = url.scheme?.lowercased(), s == "http" || s == "https",
              url.user == nil, url.password == nil else {
            reply(["status": 0, "body": ""], nil); return
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: max(0.5, min(timeout, 30)))
        request.httpMethod = "GET"
        session.dataTask(with: request) { data, response, _ in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let text = data.map { String(decoding: $0.prefix(8_000_000), as: UTF8.self) } ?? ""
            DispatchQueue.main.async { reply(["status": code, "body": text], nil) }
        }.resume()
    }

    func findLms() -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = ["\(home)/.lmstudio/bin/lms", "\(home)/.cache/lm-studio/bin/lms", "/opt/homebrew/bin/lms", "/usr/local/bin/lms"]
        return paths.first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    func send(_ id: Int, _ which: String, _ text: String) {
        web.evaluateJavaScript("window.__tokentach.data(\(id), \(jsString(which)), \(jsString(text)))")
    }

    func ended(_ id: Int, _ code: Int32) {
        lms[id] = nil
        web.evaluateJavaScript("window.__tokentach.exit(\(id), \(code))")
    }

    /// Runs `lms log stream` with fixed arguments. The page gets the id first, so early output is held back briefly.
    func startLms() -> Int {
        nextId += 1
        let id = nextId
        guard let exe = findLms() else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.send(id, "stderr", "lms command not found")
                self.ended(id, 127)
            }
            return id
        }
        let p = Process()
        p.executableURL = exe
        p.arguments = ["log", "stream", "--source", "model", "--filter", "input,output", "--stats", "--json"]
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        for (pipe, which) in [(out, "stdout"), (err, "stderr")] {
            pipe.fileHandleForReading.readabilityHandler = { [weak self] h in
                let d = h.availableData
                if d.isEmpty { h.readabilityHandler = nil; return }
                let text = String(decoding: d, as: UTF8.self)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self?.send(id, which, text) }
            }
        }
        p.terminationHandler = { [weak self] proc in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.ended(id, proc.terminationStatus) }
        }
        do {
            try p.run()
            lms[id] = p
        } catch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.send(id, "stderr", "could not start lms: \(error.localizedDescription)")
                self.ended(id, 126)
            }
        }
        return id
    }

    func setTray(_ body: [String: Any]) {
        guard let button = status.button else { return }
        let title = body["title"] as? String ?? ""
        button.toolTip = body["toolTip"] as? String
        if let icon = body["icon"] as? String, let image = imageFromDataURL(icon) {
            image.size = NSSize(width: 18, height: 18)
            image.isTemplate = true
            button.image = image
            button.imagePosition = .imageLeading
            button.title = title.isEmpty ? "" : " " + title
        } else {
            button.title = title.isEmpty ? "TokenTach" : title
        }
        let menu = NSMenu()
        menu.autoenablesItems = false
        for item in body["items"] as? [[String: Any]] ?? [] {
            if (item["separator"] as? Bool) == true { menu.addItem(.separator()); continue }
            let mi = NSMenuItem(title: item["label"] as? String ?? "", action: nil, keyEquivalent: "")
            let action = (item["action"] as? NSNumber)?.intValue ?? -1
            if action >= 0 {
                mi.target = self
                mi.action = #selector(menuClicked(_:))
                mi.tag = action
                mi.isEnabled = true
            } else {
                mi.isEnabled = false
            }
            menu.addItem(mi)
        }
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit TokenTach", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.isEnabled = true
        menu.addItem(quit)
        status.menu = menu
    }

    @objc func menuClicked(_ sender: NSMenuItem) {
        web.evaluateJavaScript("window.__tokentach.menu(\(sender.tag))")
    }

    func imageFromDataURL(_ s: String) -> NSImage? {
        guard s.hasPrefix("data:image/"), let comma = s.firstIndex(of: ","),
              let data = Data(base64Encoded: String(s[s.index(after: comma)...])) else { return nil }
        return NSImage(data: data)
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.run()
