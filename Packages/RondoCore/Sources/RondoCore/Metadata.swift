import Foundation
import ImageIO
import PDFKit

/// Read / edit / strip metadata for images, audio, video and PDF.
public enum Metadata {
    /// Editable fields per category, as (key, label).
    public static func fields(for category: FileCategory?) -> [(String, String)] {
        switch category {
        case .image: return [("title", "Title"), ("description", "Description"), ("artist", "Artist"), ("copyright", "Copyright"), ("date", "Date Taken")]
        case .audio, .video:
            return [("title", "Title"), ("artist", "Artist"), ("album", "Album"), ("date", "Year"), ("genre", "Genre"), ("comment", "Comment")]
        case .pdf: return [("title", "Title"), ("author", "Author"), ("subject", "Subject"), ("keywords", "Keywords")]
        default: return []
        }
    }

    // MARK: Read

    public static func read(_ url: URL) throws -> [String: String] {
        switch Formats.category(of: url) {
        case .image: return readImage(url)
        case .audio, .video:
            let tags = try MediaEngine.probe(url).tags
            var result: [String: String] = [:]
            for (key, value) in tags { result[key.lowercased()] = value }
            return result
        case .pdf:
            let attrs = try PDFEngine.document(url).documentAttributes ?? [:]
            var result: [String: String] = [:]
            let map: [(PDFDocumentAttribute, String)] = [
                (.titleAttribute, "title"), (.authorAttribute, "author"), (.subjectAttribute, "subject"),
                (.keywordsAttribute, "keywords"), (.creatorAttribute, "creator"), (.producerAttribute, "producer"),
            ]
            for (attr, key) in map {
                if let s = attrs[attr] as? String { result[key] = s }
                if let list = attrs[attr] as? [String] { result[key] = list.joined(separator: ", ") }
            }
            return result
        default: throw ConversionError("No metadata support for \(url.lastPathComponent)")
        }
    }

    static func readImage(_ url: URL) -> [String: String] {
        let props = ImageEngine.properties(url)
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let iptc = props[kCGImagePropertyIPTCDictionary] as? [CFString: Any] ?? [:]
        var result: [String: String] = [:]
        result["title"] = iptc[kCGImagePropertyIPTCObjectName] as? String
        result["description"] = tiff[kCGImagePropertyTIFFImageDescription] as? String
        result["artist"] = tiff[kCGImagePropertyTIFFArtist] as? String
        result["copyright"] = tiff[kCGImagePropertyTIFFCopyright] as? String
        result["date"] = exif[kCGImagePropertyExifDateTimeOriginal] as? String
        result["camera"] = [tiff[kCGImagePropertyTIFFMake], tiff[kCGImagePropertyTIFFModel]].compactMap { $0 as? String }.joined(separator: " ")
        result["gps"] = props[kCGImagePropertyGPSDictionary] != nil ? "yes" : nil
        result["width"] = (props[kCGImagePropertyPixelWidth] as? Int).map(String.init)
        result["height"] = (props[kCGImagePropertyPixelHeight] as? Int).map(String.init)
        return result.filter { !$0.value.isEmpty }
    }

    // MARK: Write

    /// Writes a copy with `values` applied; empty values clear the field.
    public static func write(_ url: URL, values: [String: String], output: URL? = nil) throws -> URL {
        let ext = canonicalExtension(of: url)
        let output = output ?? OutputNamer.output(for: url, ext: ext, suffix: " edited")
        switch Formats.category(of: url) {
        case .image: try writeImage(url, values: values, output: output)
        case .audio, .video:
            let tags = values.flatMap { ["-metadata", "\($0.key)=\($0.value)"] }
            try Shell.ffmpeg(["-i", url.path, "-map", "0", "-c", "copy", "-map_metadata", "0"] + tags + [output.path])
        case .pdf:
            let doc = try PDFEngine.document(url)
            var attrs = doc.documentAttributes ?? [:]
            let map: [String: PDFDocumentAttribute] = [
                "title": .titleAttribute, "author": .authorAttribute, "subject": .subjectAttribute, "keywords": .keywordsAttribute,
            ]
            for (key, value) in values {
                guard let attr = map[key] else { continue }
                attrs[attr] = key == "keywords" ? value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } as Any : value
            }
            doc.documentAttributes = attrs
            try writePDF(doc, to: output)
        default: throw ConversionError("No metadata support for \(url.lastPathComponent)")
        }
        return output
    }

    /// Writes `doc` without its XMP packets: PDFKit copies them, with the old author and title inside.
    /// They are blanked in place, so nothing else in the file moves.
    static func writePDF(_ doc: PDFDocument, to output: URL) throws {
        guard doc.write(to: output) else { throw ConversionError("Failed writing PDF") }
        var data = try Data(contentsOf: output)
        var position = data.startIndex
        while let name = data.range(of: Data("/Metadata".utf8), in: position..<data.endIndex) {
            position = name.upperBound
            // "/Type /Metadata" marks the packet itself; the catalog only has "/Metadata 2 0 R"
            let before = String(decoding: data[max(data.startIndex, name.lowerBound - 8)..<name.lowerBound], as: UTF8.self)
            guard before.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("/Type"),
                let objectEnd = data.range(of: Data("endobj".utf8), in: position..<data.endIndex),
                let start = data.range(of: Data("stream".utf8), in: position..<objectEnd.lowerBound),
                let end = data.range(of: Data("endstream".utf8), in: start.upperBound..<data.endIndex)
            else { continue }
            // keep the line break after "stream"
            let body = min(start.upperBound + 2, end.lowerBound)..<end.lowerBound
            data.replaceSubrange(body, with: Data(repeating: 0x20, count: body.count))
            position = end.upperBound
        }
        try data.write(to: output)
    }

    static func writeImage(_ url: URL, values: [String: String], output: URL) throws {
        var props = ImageEngine.properties(url)
        var tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        var exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        var iptc = props[kCGImagePropertyIPTCDictionary] as? [CFString: Any] ?? [:]
        func set(_ dict: inout [CFString: Any], _ key: CFString, _ field: String) {
            guard let value = values[field] else { return }
            dict[key] = value.isEmpty ? nil : value
        }
        set(&iptc, kCGImagePropertyIPTCObjectName, "title")
        set(&tiff, kCGImagePropertyTIFFImageDescription, "description")
        set(&iptc, kCGImagePropertyIPTCCaptionAbstract, "description")
        set(&tiff, kCGImagePropertyTIFFArtist, "artist")
        set(&tiff, kCGImagePropertyTIFFCopyright, "copyright")
        set(&iptc, kCGImagePropertyIPTCCopyrightNotice, "copyright")
        set(&exif, kCGImagePropertyExifDateTimeOriginal, "date")
        // cameras store these twice: a changed or cleared value must not survive in the copy
        let current = readImage(url)
        func isChanged(_ field: String) -> Bool { values[field].map { $0 != current[field] ?? "" } ?? false }
        if isChanged("artist") { iptc[kCGImagePropertyIPTCByline] = nil }
        if isChanged("date") {
            exif[kCGImagePropertyExifDateTimeDigitized] = nil
            tiff[kCGImagePropertyTIFFDateTime] = nil
            for key in [
                kCGImagePropertyIPTCDateCreated, kCGImagePropertyIPTCTimeCreated, kCGImagePropertyIPTCDigitalCreationDate,
                kCGImagePropertyIPTCDigitalCreationTime,
            ] { iptc[key] = nil }
        }
        props[kCGImagePropertyTIFFDictionary] = tiff
        props[kCGImagePropertyExifDictionary] = exif
        props[kCGImagePropertyIPTCDictionary] = iptc
        try ImageEngine.write(try ImageEngine.load(url), to: output, ext: imageOutputExt(url), quality: 0.95, metadata: props)
    }

    static func imageOutputExt(_ url: URL) -> String {
        let ext = canonicalExtension(of: url)
        return ImageEngine.utis[ext] != nil || ext == "webp" ? ext : "png"
    }

    // MARK: Strip

    public static func strip(_ url: URL, output: URL? = nil) throws -> URL {
        let ext = canonicalExtension(of: url)
        let output = output ?? OutputNamer.output(for: url, ext: Formats.category(of: url) == .image ? imageOutputExt(url) : ext, suffix: " clean")
        switch Formats.category(of: url) {
        case .image: try ImageEngine.write(try ImageEngine.load(url), to: output, ext: imageOutputExt(url), quality: 0.95, metadata: nil)
        case .audio, .video:
            // only these streams: data tracks and attachments can hold GPS positions, cover pictures (not in "V") their own metadata
            let streams = Formats.category(of: url) == .audio ? ["-map", "0:a"] : ["-map", "0:V?", "-map", "0:a?", "-map", "0:s?"]
            try Shell.ffmpeg(
                ["-i", url.path] + streams + [
                    "-c", "copy", "-map_metadata", "-1", "-map_chapters", "-1",
                    "-fflags", "+bitexact", "-flags:v", "+bitexact", "-flags:a", "+bitexact", output.path,
                ])
        case .pdf:
            let doc = try PDFEngine.document(url)
            doc.documentAttributes = [:]
            try writePDF(doc, to: output)
        default: throw ConversionError("No metadata support for \(url.lastPathComponent)")
        }
        return output
    }
}
