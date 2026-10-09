import Foundation
import KimlikCore

/// Built-in German document templates plus the ones the user adds; user templates persist across launches.
@MainActor
@Observable
final class TemplateStore {
    private(set) var custom: [DocumentTemplate]
    private let defaults: UserDefaults
    private static let key = "customTemplates"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let data = defaults.data(forKey: Self.key) ?? Data()
        custom = (try? JSONDecoder().decode([DocumentTemplate].self, from: data)) ?? []
    }

    var all: [DocumentTemplate] { DocumentTemplate.builtIn + custom }

    func isCustom(_ template: DocumentTemplate) -> Bool { custom.contains(template) }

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
