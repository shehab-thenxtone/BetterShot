import AppKit

// Tooltips (every button's .help text) wait about a second and a half by default; show them after 150 ms.
UserDefaults.standard.register(defaults: ["NSInitialToolTipDelay": 150])

let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.setActivationPolicy(.accessory) // menu-bar agent: no Dock icon
application.run()
