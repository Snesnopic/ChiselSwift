import Foundation
import ChiselKit
import UniformTypeIdentifiers

/// Represents a file enqueued for processing.
/// This structure tracks the file's state, size, and nested children if it's a container.
struct FileItem: Identifiable, Equatable {
    let id = UUID()

    /// The original location of the file.
    var url: URL

    /// The temporary working copy used during compression.
    var tempURL: URL

    /// Current processing status.
    var status: ProcessingStatus

    /// Original file size in bytes.
    var size: Int64

    /// Compressed file size in bytes, if applicable.
    var sizeAfter: Int64?

    /// The file extension in lowercase.
    var originalExtension: String

    /// Nested files if the current file is a container format.
    var children: [FileItem]?

    /// Processing logs associated with this file.
    var logs: [String] = []

    // localized reason chisel left it as it was, when the user can do something about it
    var skipNote: String?

    // for queued files: where it was found (a symlink's own path) and the folder it was added with,
    // which lay out the output folder, and the original as it was when its working copy was made
    var listedURL: URL?
    var importFolder: URL?
    var stamp: FileStamp?

    static var readOnlyNote: String {
        String(localized: "Read-only", comment: "File inspector value: the file was skipped because it can't be written.")
    }
    static var changedDuringRunNote: String {
        String(localized: "Changed during the run", comment: "File inspector value: the file was skipped because something else changed it while Chisel was working on it.")
    }

    var savingPercentage: Double? {
            guard let sizeAfter = sizeAfter, size > 0 else { return nil }
            let gain = Double(size - sizeAfter)
            return (gain / Double(size)) * 100
        }

    /// The processing lifecycle status of a file.
    enum ProcessingStatus: Equatable {
        case pending
        case processing
        case noGain
        case skipped
        case completed(URL)
        case simulated
        case error(String)
        case stopped
    }

    /// Derives the appropriate SF Symbol based on the file extension.
    var typeIconName: String {
            return Chisel.category(forExtension: originalExtension).iconName
        }

    /// The best URL to preview this file's current content, if any.
    /// Prefers the original location (finalizing leaves it valid, whichever mode is
    /// used), falling back to the temporary working copy when that's all that exists
    /// (mid-processing, or an extracted child whose container was never reassembled).
    var previewURL: URL? {
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
            if FileManager.default.fileExists(atPath: tempURL.path) {
                return tempURL
            }
            return nil
        }
}

// size and modification date, to tell whether something changed a file since its working copy was made
nonisolated struct FileStamp: Equatable {
    let size: Int64
    let modified: Date

    init?(of url: URL) {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? Int64, let modified = attributes[.modificationDate] as? Date else { return nil }
        self.size = size
        self.modified = modified
    }
}

extension URL {
    // a symlink copied as is still points at the user's file, and chisel writes through symlinks
    nonisolated var followingSymlink: URL {
        let isSymlink = (try? resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true
        return isSymlink ? resolvingSymlinksInPath() : self
    }
}

extension FileCategory {
    var displayName: String {
        switch self {
        case .image: return String(localized: "Image")
        case .audio: return String(localized: "Audio")
        case .video: return String(localized: "Video")
        case .document: return String(localized: "Document")
        case .archive: return String(localized: "Archive")
        case .font: return String(localized: "Font")
        case .scientific: return String(localized: "Scientific")
        case .database: return String(localized: "Database")
        case .unknown: return String(localized: "Unknown")
        }
    }
    // map engine category to sf symbol
    var iconName: String {
        switch self {
        case .image: return "photo"
        case .audio: return "waveform"
        case .video: return "film"
        case .document: return "doc.richtext"
        case .archive: return "doc.zipper"
        case .font: return "textformat"
        case .scientific: return "flask"
        case .database: return "cylinder.split.1x2"
        case .unknown: return "doc"
        }
    }
}
