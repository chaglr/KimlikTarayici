/// Bounded navigation shared by the first-run guide and its keyboard controls.
public struct GuideNavigation: Equatable, Sendable {
    public static let pageCount = 4
    public private(set) var page = 0
    public var isLastPage: Bool { page == Self.pageCount - 1 }

    public init() {}
    public mutating func back() { page = max(0, page - 1) }
    public mutating func next() { page = min(Self.pageCount - 1, page + 1) }
}
