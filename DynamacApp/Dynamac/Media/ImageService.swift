import Foundation

/// Small shared downloader for album art. Keeps a modest disk cache, no cookies, short timeouts.
final class ImageService {
    static let shared = ImageService()

    enum DownloadFailure: Error { case badStatus, tooLarge }

    private static let maxBytes = 20 * 1_024 * 1_024
    private let session: URLSession

    private init() {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: 4 * 1_024 * 1_024, diskCapacity: 40 * 1_024 * 1_024, directory: nil)
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 15
        session = URLSession(configuration: configuration)
    }

    func fetchImageData(from url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw DownloadFailure.badStatus
        }
        guard data.count <= Self.maxBytes else { throw DownloadFailure.tooLarge }
        return data
    }
}
