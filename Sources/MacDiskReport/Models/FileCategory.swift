import SwiftUI

enum FileCategory: String, CaseIterable, Identifiable, Hashable, Sendable {
    case videos = "Vidéos"
    case images = "Images"
    case audio = "Audio"
    case archives = "Archives & Disques"
    case applications = "Applications"
    case documents = "Documents"
    case code = "Code & Dev"
    case data = "Données & Bases"
    case other = "Autres"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .videos: return "film.fill"
        case .images: return "photo.fill"
        case .audio: return "music.note"
        case .archives: return "archivebox.fill"
        case .applications: return "app.badge.fill"
        case .documents: return "doc.text.fill"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .data: return "cylinder.split.1x2.fill"
        case .other: return "doc.fill"
        }
    }

    var color: Color {
        switch self {
        case .videos: return Color(red: 0.91, green: 0.30, blue: 0.24)
        case .images: return Color(red: 0.20, green: 0.60, blue: 0.86)
        case .audio: return Color(red: 0.61, green: 0.35, blue: 0.71)
        case .archives: return Color(red: 0.95, green: 0.61, blue: 0.07)
        case .applications: return Color(red: 0.10, green: 0.74, blue: 0.61)
        case .documents: return Color(red: 0.18, green: 0.80, blue: 0.44)
        case .code: return Color(red: 0.36, green: 0.42, blue: 0.75)
        case .data: return Color(red: 0.90, green: 0.49, blue: 0.13)
        case .other: return Color(red: 0.58, green: 0.65, blue: 0.65)
        }
    }

    static func classify(fileExtension ext: String, isPackage: Bool = false) -> FileCategory {
        let lower = ext.lowercased()
        if isPackage && (lower == "app" || lower == "kext" || lower == "plugin" || lower == "framework") {
            return .applications
        }

        switch lower {
        case "mp4", "mov", "mkv", "avi", "wmv", "flv", "webm", "m4v", "mpg", "mpeg", "m2ts", "mts", "3gp", "vob":
            return .videos
        case "jpg", "jpeg", "png", "gif", "webp", "heic", "heif", "tiff", "tif", "bmp", "svg", "raw", "cr2", "nef", "arw", "dng", "psd", "ai", "ico", "icns":
            return .images
        case "mp3", "wav", "aac", "flac", "m4a", "ogg", "wma", "aiff", "aif", "opus", "alac", "mid", "midi":
            return .audio
        case "zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "rar", "dmg", "iso", "pkg", "xip", "cab", "zst", "img", "sparseimage", "sparsebundle":
            return .archives
        case "app", "ipa", "apk", "exe", "msi", "deb", "rpm", "appimage", "framework", "dylib", "bundle":
            return .applications
        case "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key", "odt", "ods", "odp", "txt", "rtf", "rtfd", "md", "markdown", "epub", "csv", "tsv":
            return .documents
        case "swift", "c", "h", "cpp", "hpp", "cc", "m", "mm", "py", "js", "jsx", "ts", "tsx", "html", "htm", "css", "scss", "sass", "json", "xml", "yaml", "yml", "toml", "rs", "go", "java", "kt", "rb", "php", "sh", "zsh", "bash", "pl", "lua", "r", "sql", "gradle", "pbxproj", "xcodeproj", "xcworkspace", "lock", "wasm":
            return .code
        case "db", "sqlite", "sqlite3", "realm", "parquet", "avro", "bin", "dat", "log", "vmdk", "vdi", "qcow2", "rawdisk", "gguf", "safetensors", "ckpt", "pt", "pth", "onnx", "h5", "pkl", "cache", "index":
            return .data
        default:
            return .other
        }
    }
}
