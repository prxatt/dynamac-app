import Foundation

extension URL {
    /// Runs `accessor` while security-scoped access is open. A URL that is not
    /// security-scoped simply reports no access started; the closure still runs.
    func accessSecurityScopedResource<Result>(accessor: (URL) throws -> Result) rethrows -> Result {
        let opened = startAccessingSecurityScopedResource()
        defer { if opened { stopAccessingSecurityScopedResource() } }
        return try accessor(self)
    }

    func accessSecurityScopedResource<Result>(accessor: (URL) async throws -> Result) async rethrows -> Result {
        let opened = startAccessingSecurityScopedResource()
        defer { if opened { stopAccessingSecurityScopedResource() } }
        return try await accessor(self)
    }
}

extension [URL] {
    /// Opens access for every URL, hands the whole list over, then closes only the
    /// ones that actually opened.
    func accessSecurityScopedResources<Result>(accessor: ([URL]) async throws -> Result) async rethrows -> Result {
        let opened = filter { $0.startAccessingSecurityScopedResource() }
        defer { opened.forEach { $0.stopAccessingSecurityScopedResource() } }
        return try await accessor(self)
    }
}
