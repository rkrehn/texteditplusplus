import AppKit

let application = NSApplication.shared
let mainDelegate = AppDelegate()
application.delegate = mainDelegate
application.setActivationPolicy(.regular)
application.run()
