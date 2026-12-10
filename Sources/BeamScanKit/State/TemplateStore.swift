import Foundation
import BeamScanCore

/// The document country's built-in templates plus the ones the user adds; both persist across launches.
@MainActor
@Observable
final class TemplateStore {
    private(set) var custom: [DocumentTemplate]
    private let defaults: UserDefaults
    private static let key = "customTemplates"
    private static let countryKey = "documentCountry"

    /// A region from `DocumentTemplate.supportedRegions`, or "" for the generic set.
    var country: String {
        didSet { defaults.set(country, forKey: Self.countryKey) }
    }

    init(defaults: UserDefaults = .standard, locale: Locale = .current) {
        self.defaults = defaults
        let data = defaults.data(forKey: Self.key) ?? Data()
        custom = (try? JSONDecoder().decode([DocumentTemplate].self, from: data)) ?? []
        let region = defaults.string(forKey: Self.countryKey) ?? locale.region?.identifier ?? ""
        country = DocumentTemplate.supportedRegions.contains(region) ? region : ""
    }

    var builtIn: [DocumentTemplate] { DocumentTemplate.builtIn(for: country) }
    /// A custom template named like a built-in one (added under another country, or before built-ins had that name)
    /// stays saved but is hidden while that built-in shows: names are the ids.
    var all: [DocumentTemplate] {
        let names = Set(builtIn.map { $0.name.lowercased() })
        return builtIn + custom.filter { !names.contains($0.name.lowercased()) }
    }

    /// Adds a template; returns nil for an empty name or one that already exists.
    @discardableResult
    func add(name: String, hasBack: Bool) -> DocumentTemplate? {
        let template = DocumentTemplate(name: name, hasBack: hasBack)
        guard !template.name.isEmpty, !all.contains(where: { $0.name.lowercased() == template.name.lowercased() })
        else { return nil }
        custom.append(template)
        save()
        return template
    }

    func remove(_ template: DocumentTemplate) {
        custom.removeAll { $0 == template }
        save()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(custom), forKey: Self.key)
    }
}
