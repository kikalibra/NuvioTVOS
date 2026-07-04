import SwiftUI

/// Add-on catalog/stream source. The management UI lives in
/// Settings → Integrations → Add-ons (see `AddonsSettingsSection`).
struct AddonItem: Identifiable, Equatable {
    let id: String
    let name: String
    let description: String
    let version: String
    let logoSystemName: String
    let isOfficial: Bool
    var isInstalled: Bool

    /// User-managed sources only; nothing is locked by default.
    var isLocked: Bool { false }

    static let defaults: [AddonItem] = [
        AddonItem(id: "custom-stremio", name: "Add-on Stremio", description: "Instala tus propios manifiestos desde Ajustes > Add-ons.", version: "1.0.0", logoSystemName: "link", isOfficial: false, isInstalled: false)
    ]
}
