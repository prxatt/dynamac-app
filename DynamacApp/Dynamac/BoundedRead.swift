import Foundation

/// Reads a file only when it is a sensible size. Several files Dynamac reads (agent status, the shelf, to-dos) can be
/// written by other programs on the Mac, and one that is gigabytes long must not be pulled into memory every few seconds.
enum BoundedRead {
    static func data(at url: URL, maxBytes: Int) -> Data? {
        guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= maxBytes else { return nil }
        return try? Data(contentsOf: url)
    }
}
