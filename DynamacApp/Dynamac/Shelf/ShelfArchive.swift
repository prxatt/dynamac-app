import Foundation

/// Builds ZIP archives with `/usr/bin/zip`. Output lives in the temporary area and a failed or
/// cancelled run never leaves a partial archive behind.
enum ShelfArchive {
    enum Failure: LocalizedError, Equatable {
        case emptySelection
        case unreadable(String)
        case outputInsideInput
        case failed

        var errorDescription: String? {
            switch self {
            case .emptySelection: "Select files to compress."
            case .unreadable(let name): "Could not read '\(name)'. No archive was created."
            case .outputInsideInput: "The archive cannot be created inside one of the selected items."
            case .failed: "Could not create the ZIP. No incomplete archive was kept."
            }
        }
    }

    /// One source becomes "<name>.zip"; several are staged under collision-safe names as "Archive.zip".
    static func makeZip(from sources: [URL]) async throws -> URL {
        let flag = CancelFlag()
        return try await withTaskCancellationHandler {
            try await Task.detached(priority: .userInitiated) { [sources] in
                try create(from: sources, into: ShelfTemporaryFiles.root, isCancelled: { flag.isSet })
            }.value
        } onCancel: {
            flag.set()
        }
    }

    /// Creates `<into>/<UUID>/<Name>.zip`. On any failure nothing is left behind, including `into`
    /// when this call created it.
    static func create(
        from sources: [URL], suggestedName: String? = nil, into output: URL,
        isCancelled: @escaping () -> Bool = { false }
    ) throws -> URL {
        guard !sources.isEmpty else { throw Failure.emptySelection }
        let fm = FileManager.default
        for source in sources {
            guard source.isFileURL, fm.isReadableFile(atPath: source.path) else {
                throw Failure.unreadable(source.lastPathComponent)
            }
        }
        let outputParts = output.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        for source in sources {
            let parts = source.resolvingSymlinksInPath().standardizedFileURL.pathComponents
            if outputParts.starts(with: parts) { throw Failure.outputInsideInput }
        }

        var name: String
        if let suggestedName {
            name = ShelfTemporaryFiles.sanitizedName(suggestedName)
        } else {
            name = sources.count == 1 ? sources[0].lastPathComponent : "Archive"
        }
        if !name.lowercased().hasSuffix(".zip") || suggestedName == nil && sources.count == 1 {
            name += ".zip"
        }
        name = ShelfTemporaryFiles.sanitizedName(name)

        let createdRoot = !fm.fileExists(atPath: output.path)
        let folder = output.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let staging = fm.temporaryDirectory.appendingPathComponent("dynamac-zip-" + UUID().uuidString, isDirectory: true)

        func discard() {
            try? fm.removeItem(at: folder)
            try? fm.removeItem(at: staging)
            if createdRoot, (try? fm.contentsOfDirectory(atPath: output.path))?.isEmpty ?? false {
                try? fm.removeItem(at: output)
            }
        }

        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let workDirectory: URL
            let entries: [String]
            if sources.count == 1 {
                workDirectory = sources[0].deletingLastPathComponent()
                entries = [sources[0].lastPathComponent]
            } else {
                try fm.createDirectory(at: staging, withIntermediateDirectories: true)
                entries = try stage(sources, into: staging)
                workDirectory = staging
            }
            let partial = folder.appendingPathComponent("partial-\(UUID().uuidString).zip")
            try runZip(output: partial, entries: entries, in: workDirectory, isCancelled: isCancelled)
            let finalURL = folder.appendingPathComponent(name)
            try fm.moveItem(at: partial, to: finalURL)
            try? fm.removeItem(at: staging)
            return finalURL
        } catch let error as Failure {
            discard()
            throw error
        } catch is CancellationError {
            discard()
            throw CancellationError()
        } catch {
            discard()
            throw Failure.failed
        }
    }

    /// Copies each source into `folder`, adding " (2)", " (3)", ... before the extension on collisions.
    static func stage(_ sources: [URL], into folder: URL) throws -> [String] {
        let fm = FileManager.default
        var used = Set<String>()
        var names: [String] = []
        for source in sources {
            let original = source.lastPathComponent
            let base = (original as NSString).deletingPathExtension
            let ext = (original as NSString).pathExtension
            var candidate = original
            var counter = 2
            while used.contains(candidate.lowercased()) {
                candidate = ext.isEmpty ? "\(base) (\(counter))" : "\(base) (\(counter)).\(ext)"
                counter += 1
            }
            used.insert(candidate.lowercased())
            try fm.copyItem(at: source.resolvingSymlinksInPath(), to: folder.appendingPathComponent(candidate))
            names.append(candidate)
        }
        return names
    }

    private static func runZip(
        output: URL, entries: [String], in directory: URL, isCancelled: () -> Bool
    ) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        // -r recurse, -q quiet, -X no extra attributes, -MM every file must be readable, -nw literal names.
        process.arguments = ["-r", "-q", "-X", "-MM", "-nw", output.path, "--"] + entries
        process.currentDirectoryURL = directory
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        while process.isRunning {
            if isCancelled() {
                process.terminate()
                process.waitUntilExit()
                throw CancellationError()
            }
            Thread.sleep(forTimeInterval: 0.03)
        }
        guard process.terminationStatus == 0 else { throw Failure.failed }
    }
}

private final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
    func set() { lock.lock(); value = true; lock.unlock() }
}
