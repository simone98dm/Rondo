import Foundation

/// ZIP/TAR/GZIP via ditto and bsdtar. bsdtar (libarchive) also reads RAR.
public enum Archive {
    /// Throws when the disk is almost full, so an archive that expands without end stops before it fills it.
    static func checkSpace(_ dir: URL, minimumFree: Int = 1_000_000_000) throws {
        // a new URL: resource values are cached. The second number counts space macOS can free, but is 0 on some disks
        let values = try? URL(fileURLWithPath: dir.path)
            .resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        guard let free = values?.volumeAvailableCapacity,
            max(Int64(free), values?.volumeAvailableCapacityForImportantUsage ?? 0) < Int64(minimumFree)
        else { return }
        throw ConversionError("Stopped extracting: less than 1 GB of disk space is left")
    }

    /// Removes locks and access rules that came with the archive: they would stop `copyQuarantine` and the cleanup.
    private static func unlock(_ dir: URL) throws {
        try Shell.run("/usr/bin/chflags", ["-R", "nouchg", dir.path])
        try Shell.run("/bin/chmod", ["-R", "-N", dir.path])
    }

    public static func extract(_ input: URL, to dir: URL) throws {
        try checkSpace(dir)
        switch canonicalExtension(of: input) {
        case "zip": try Zip.extract(input, to: dir)
        case "gz":
            let out = dir.appendingPathComponent(OutputNamer.baseName(of: input))
            try Shell.run("/bin/sh", ["-c", "exec /usr/bin/gzip -dc \"$0\" > \"$1\"", input.path, out.path], watching: { try checkSpace(dir) })
        default: try Shell.run("/usr/bin/tar", ["-xf", input.path, "-C", dir.path], watching: { try checkSpace(dir) })
        }
    }

    /// Marks `output` like the first downloaded file among `urls`, looking inside folders too.
    static func copyQuarantine(fromFirstOf urls: [URL], to output: URL) throws {
        func isMarked(_ url: URL) -> Bool { getxattr(url.path, "com.apple.quarantine", nil, 0, 0, XATTR_NOFOLLOW) > 0 }
        for url in urls {
            if isMarked(url) { return try copyQuarantine(from: url, to: output) }
            let items = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)
            while let item = items?.nextObject() as? URL {
                if isMarked(item) { return try copyQuarantine(from: item, to: output) }
            }
        }
    }

    /// Copies the "downloaded from the internet" mark to `output` and everything in it, so Gatekeeper still checks it:
    /// tar and gzip drop it. Throws rather than leave an unmarked file behind.
    static func copyQuarantine(from input: URL, to output: URL) throws {
        let name = "com.apple.quarantine"
        let size = getxattr(input.path, name, nil, 0, 0, 0)
        guard size > 0 else { return }
        var value = [UInt8](repeating: 0, count: size)
        guard getxattr(input.path, name, &value, size, 0, 0) == size else { throw ConversionError("Can't read the quarantine of \(input.lastPathComponent)") }

        func mark(_ url: URL) throws {
            var info = stat()
            guard lstat(url.path, &info) == 0 else { throw ConversionError("Can't quarantine \(url.lastPathComponent)") }
            guard info.st_mode & S_IFMT != S_IFLNK else { return }
            // a read-only file refuses attributes: make it writable for a moment
            let mode = info.st_mode & 0o7777
            let isReadOnly = mode & S_IWUSR == 0
            if isReadOnly { chmod(url.path, mode | S_IWUSR) }
            defer { if isReadOnly { chmod(url.path, mode) } }
            guard setxattr(url.path, name, value, size, 0, XATTR_NOFOLLOW) == 0 else {
                throw ConversionError("Can't quarantine \(url.lastPathComponent)")
            }
        }
        try mark(output)
        guard try output.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else { return }
        var failure: Error?
        let items = FileManager.default.enumerator(at: output, includingPropertiesForKeys: nil) { _, error in
            failure = error; return false
        }
        while let url = items?.nextObject() as? URL { try mark(url) }
        if let failure { throw failure }
    }

    /// `name` as a tar operand: a leading "@" or "-" would be read as an archive to include or an option.
    static func operand(_ name: String) -> String { name.hasPrefix("@") || name.hasPrefix("-") ? "./" + name : name }

    /// Archives `item` (file or folder) keeping its name as the top-level entry.
    public static func create(from item: URL, to output: URL, ext: String) throws {
        let parent = item.deletingLastPathComponent()
        switch ext {
        case "zip":
            // --keepParent on a plain file would also store its parent folder; only folders need it.
            let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            try Shell.run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc"] + (isDir == true ? ["--keepParent"] : []) + [item.path, output.path])
        case "tar": try Shell.run("/usr/bin/tar", ["-cf", output.path, "-C", parent.path, operand(item.lastPathComponent)])
        case "tar.gz": try Shell.run("/usr/bin/tar", ["-czf", output.path, "-C", parent.path, operand(item.lastPathComponent)])
        default: throw ConversionError("Unsupported archive output \(ext)")
        }
    }

    /// Repacks an archive as another format, or extracts it to a folder ("folder").
    public static func convert(_ input: URL, to ext: String, output: URL) throws {
        if ext == "folder" {
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            do {
                try extract(input, to: output)
                try unlock(output)
                return try copyQuarantine(from: input, to: output)
            } catch {
                // half an archive, possibly unmarked. The folder is new: its name was free
                try? unlock(output)
                _ = try? Shell.run("/bin/chmod", ["-R", "u+rwX", output.path])
                try? FileManager.default.removeItem(at: output)
                throw error
            }
        }
        try TempDir.with { dir in
            let root = dir.appendingPathComponent(OutputNamer.baseName(of: input))
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try extract(input, to: root)
            try unlock(root)
            // Single top-level folder inside? Archive that instead of double-nesting.
            let entries = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey])
                .filter { !$0.lastPathComponent.hasPrefix(".") && $0.lastPathComponent != "__MACOSX" }
            let isDir = (try? entries.first?.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            try create(from: entries.count == 1 && isDir == true ? entries[0] : root, to: output, ext: ext)
        }
        try copyQuarantine(from: input, to: output)
    }

    public static func list(_ input: URL) throws -> [String] {
        try Shell.run("/usr/bin/tar", ["-tf", input.path]).split(separator: "\n").map(String.init)
    }
}
