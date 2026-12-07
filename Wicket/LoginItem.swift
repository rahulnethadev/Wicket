import ServiceManagement

/// Registers Wicket as a login item through macOS's own Login Items list.
enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// macOS may need the user to allow it in System Settings → Login Items.
    static var needsApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }

    static func set(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
                if needsApproval { SMAppService.openSystemSettingsLoginItems() }
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Fall back to letting the user add it by hand.
            SMAppService.openSystemSettingsLoginItems()
        }
    }
}
