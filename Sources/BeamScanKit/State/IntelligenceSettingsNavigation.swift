import SwiftUI

@MainActor
@Observable
final class IntelligenceSettingsNavigation {
    static let shared = IntelligenceSettingsNavigation()
    var selectIntelligence = false
}
