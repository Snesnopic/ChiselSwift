import Foundation

/// Determines how the compressed files are saved relative to their originals.
enum OutputMode: String, CaseIterable, Identifiable {
    /// The original file is overwritten by the compressed version.
    case overwrite

    /// The compressed file is saved next to the original, with a suffix (e.g. .compressed).
    case sideBySide

    /// The original file is renamed to a backup (e.g. .original), and the compressed file takes its place.
    case keepOriginal

    /// The compressed file is placed into a user-specified custom directory.
    case outputFolder

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overwrite:
            return String(localized: "Overwrite")
        case .sideBySide:
            return String(localized: "Alongside original (a.compressed.pdf)")
        case .keepOriginal:
            return String(localized: "Rename original (a.original.pdf)")
        case .outputFolder:
            return String(localized: "Custom output folder")
        }
    }

    /// Moves `compressed` where this mode puts the result for `original`, and returns its new location.
    /// In the output folder it goes to `layoutPath` when given, else under the original's name.
    nonisolated func place(_ compressed: URL, for original: URL, outputFolder: URL?, layoutPath: String? = nil) throws -> URL {
        let fm = FileManager.default
        let originalNoExt = original.deletingPathExtension()
        let ext = original.pathExtension

        // start access to the original resource (held by the bookmark/active access)
        guard original.startAccessingSecurityScopedResource() else {
            throw NSError(domain: "ChiselError", code: 1, userInfo: [NSLocalizedDescriptionKey: "PERMISSION DENIED FOR ORIGINAL FILE"])
        }
        defer { original.stopAccessingSecurityScopedResource() }

        // the working copy was made writable for chisel: the result takes the original's permissions back
        let originalPermissions = (try? fm.attributesOfItem(atPath: original.path))?[.posixPermissions]
        func restoringPermissions(_ result: URL) -> URL {
            if let originalPermissions {
                try? fm.setAttributes([.posixPermissions: originalPermissions], ofItemAtPath: result.path)
            }
            return result
        }

        switch self {
        case .overwrite:
            print("OVERWRITING ORIGINAL: \(original.lastPathComponent)")
            return restoringPermissions(try Self.replace(original, with: compressed))

        case .sideBySide:
            let newURL = Self.uniqueURL(for: originalNoExt.appendingPathExtension("compressed").appendingPathExtension(ext))
            print("SAVING SIDE-BY-SIDE: \(newURL.lastPathComponent)")
            try fm.moveItem(at: compressed, to: newURL)
            return restoringPermissions(newURL)

        case .keepOriginal:
            let backupURL = Self.uniqueURL(for: originalNoExt.appendingPathExtension("original").appendingPathExtension(ext))
            print("CREATING BACKUP AND SWAPPING: \(backupURL.lastPathComponent)")
            try fm.moveItem(at: original, to: backupURL)
            try fm.moveItem(at: compressed, to: original)
            return restoringPermissions(original)

        case .outputFolder:
            guard let outputFolder else {
                throw NSError(domain: "ChiselError", code: 2, userInfo: [NSLocalizedDescriptionKey: "NO OUTPUT FOLDER SELECTED"])
            }
            guard outputFolder.startAccessingSecurityScopedResource() else {
                throw NSError(domain: "ChiselError", code: 3, userInfo: [NSLocalizedDescriptionKey: "PERMISSION DENIED FOR OUTPUT FOLDER"])
            }
            defer { outputFolder.stopAccessingSecurityScopedResource() }

            let target = outputFolder.appendingPathComponent(layoutPath ?? original.lastPathComponent)
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            let destURL = Self.uniqueURL(for: target)
            print("MOVING TO CUSTOM FOLDER: \(destURL.path)")
            try fm.moveItem(at: compressed, to: destURL)
            return restoringPermissions(destURL)
        }
    }

    // replaceItemAt can't cross volumes: a result from another one (e.g. for an external disk) moves to the original's first
    nonisolated private static func replace(_ original: URL, with compressed: URL) throws -> URL {
        let fm = FileManager.default
        let volumes = [original, compressed].map { (try? $0.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier as? NSObject }
        if let volume = volumes[0], volume.isEqual(volumes[1]) {
            return try fm.replaceItemAt(original, withItemAt: compressed) ?? original
        }
        let folder = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: original, create: true)
        defer { try? fm.removeItem(at: folder) }
        let staged = folder.appendingPathComponent(original.lastPathComponent)
        // the working copy stays where it is until the original is replaced, for the intent to return if that fails
        try fm.copyItem(at: compressed, to: staged)
        let result = try fm.replaceItemAt(original, withItemAt: staged) ?? original
        try? fm.removeItem(at: compressed)
        return result
    }

    enum PlacementError: Error {
        // the original changed since its working copy was made: placing the result would lose that change
        case changedDuringRun
    }

    // what chisel checks only on files it replaces in place, i.e. the working copies here: like chisel_app, a mode that
    // writes next to the original needs a writable folder, overwriting needs a writable file, the output folder takes anything
    nonisolated func leavesAsReadOnly(_ original: URL) -> Bool {
        let fm = FileManager.default
        switch self {
        case .overwrite:
            #if os(macOS)
            // and a writable folder, as chisel needs in place; on iOS the folder of a file picked from another app can't tell
            return !fm.isWritableFile(atPath: original.path) || !fm.isWritableFile(atPath: original.deletingLastPathComponent().path)
            #else
            return !fm.isWritableFile(atPath: original.path)
            #endif
        case .sideBySide, .keepOriginal:
            return !fm.isWritableFile(atPath: original.deletingLastPathComponent().path)
        case .outputFolder:
            return false
        }
    }

    // a copy keeps a read-only original's permissions, and chisel would skip it
    nonisolated static func makeOwnerWritable(_ url: URL) {
        let fm = FileManager.default
        guard let permissions = (try? fm.attributesOfItem(atPath: url.path))?[.posixPermissions] as? Int, permissions & 0o200 == 0 else { return }
        try? fm.setAttributes([.posixPermissions: permissions | 0o200], ofItemAtPath: url.path)
    }

    // as chisel_app lays out an output folder: results keep their path relative to the deepest folder holding
    // everything that was added, where an added folder counts as itself and an added file as its folder
    nonisolated static func layoutFolder(forAdded url: URL) -> URL {
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
        return exists && isDirectory.boolValue ? url : url.deletingLastPathComponent()
    }

    nonisolated static func layoutBase(_ folders: [URL]) -> URL? {
        var common: [String]?
        for folder in folders {
            let parts = folder.resolvingSymlinksInPath().pathComponents
            common = common.map { Array(zip($0, parts).prefix { $0.0 == $0.1 }.map(\.0)) } ?? parts
        }
        guard let common, !common.isEmpty else { return nil }
        return URL(fileURLWithPath: NSString.path(withComponents: common), isDirectory: true)
    }

    // `file` is where it was found, a symlink's own path; outside the base it keeps its whole path
    nonisolated static func layoutPath(of file: URL, base: URL?) -> String {
        let parts = file.deletingLastPathComponent().resolvingSymlinksInPath().pathComponents + [file.lastPathComponent]
        if let base {
            let baseParts = base.pathComponents
            if parts.count > baseParts.count, Array(parts.prefix(baseParts.count)) == baseParts {
                return parts.dropFirst(baseParts.count).joined(separator: "/")
            }
        }
        return parts.dropFirst().joined(separator: "/")
    }

    enum OutputFolderProblem: Error, CustomLocalizedStringResourceConvertible {
        case unavailable
        case isInputFolder

        var localizedStringResource: LocalizedStringResource {
            switch self {
            case .unavailable:
                return LocalizedStringResource("The output folder isn't available. Choose a different one.", comment: "Error when a run can't start: the output folder is missing and can't be created.")
            case .isInputFolder:
                return LocalizedStringResource("The output folder is the folder the files come from. Choose a different one.", comment: "Error when a run can't start: results would land among the files being compressed.")
            }
        }
    }

    // chisel_app won't start an output folder run without a usable folder, or into the folder the files come from
    nonisolated static func problem(with outputFolder: URL, base: URL?) -> OutputFolderProblem? {
        let fm = FileManager.default
        let accessing = outputFolder.startAccessingSecurityScopedResource()
        defer { if accessing { outputFolder.stopAccessingSecurityScopedResource() } }
        try? fm.createDirectory(at: outputFolder, withIntermediateDirectories: true)
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: outputFolder.path, isDirectory: &isDirectory), isDirectory.boolValue else { return .unavailable }
        guard let base else { return nil }
        let ids = [base, outputFolder].compactMap { (try? $0.resourceValues(forKeys: [.fileResourceIdentifierKey]))?.fileResourceIdentifier as? NSObject }
        let same = ids.count == 2 ? ids[0].isEqual(ids[1]) : base.path == outputFolder.resolvingSymlinksInPath().path
        return same ? .isInputFolder : nil
    }

    /// Resolves the output folder bookmark saved by the settings.
    nonisolated static func resolveOutputFolder(from bookmark: Data) -> (url: URL, isStale: Bool)? {
        var isStale = false
        do {
            #if os(macOS)
            let options: URL.BookmarkResolutionOptions = .withSecurityScope
            #else
            let options: URL.BookmarkResolutionOptions = []
            #endif
            let url = try URL(resolvingBookmarkData: bookmark, options: options, relativeTo: nil, bookmarkDataIsStale: &isStale)
            return (url, isStale)
        } catch {
            print("ERROR RESOLVING BOOKMARK: \(error)")
            return nil
        }
    }

    nonisolated private static func uniqueURL(for url: URL) -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return url }

        let dir = url.deletingLastPathComponent()
        let ext = url.pathExtension
        let name = url.deletingPathExtension().lastPathComponent

        var counter = 1
        var newURL = url
        while fm.fileExists(atPath: newURL.path) {
            newURL = dir.appendingPathComponent("\(name)-\(counter)").appendingPathExtension(ext)
            counter += 1
        }
        return newURL
    }
}
