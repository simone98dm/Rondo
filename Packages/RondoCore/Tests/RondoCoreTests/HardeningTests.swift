import AppKit
import ImageIO
import PDFKit
import XCTest

@testable import RondoCore

/// Files that point at other files, metadata that must really go, and exports that must stay harmless.
final class HardeningTests: XCTestCase {
    private var dir: URL!
    override func setUpWithError() throws { dir = try TempDir.make() }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: dir) }

    private func put(_ name: String, _ text: String) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func jpeg(_ name: String, _ metadata: [CFString: Any] = [:]) throws -> URL {
        let url = dir.appendingPathComponent(name)
        let ctx = try XCTUnwrap(ImageEngine.context(width: 40, height: 40))
        try ImageEngine.write(try XCTUnwrap(ctx.makeImage()), to: url, ext: "jpg", quality: 0.9, metadata: metadata)
        return url
    }

    // MARK: SVG

    private func svg(_ body: String, prolog: String = "") throws -> URL {
        try put(
            "\(UUID().uuidString).svg",
            "\(prolog)<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" width=\"64\" height=\"64\">\(body)</svg>")
    }

    func testSVGCannotLoadOtherFiles() throws {
        let image = try jpeg("red.jpg")
        let bodies = [
            "<image width=\"64\" height=\"64\" href=\"red.jpg\"/>",
            "<image width=\"64\" height=\"64\" xlink:href=\"\(image.path)\"/>",
            "<image width=\"64\" height=\"64\" href=\"\(image.absoluteString)\"/>",
            "<image width=\"64\" height=\"64\" href=\"https://example.com/a.png\"/>",
            "<rect width=\"64\" height=\"64\" fill=\"url(other.svg#a)\"/>",
            "<rect width=\"64\" height=\"64\" style=\"fill:url('other.svg#a')\"/>",
            "<style>@import 'a.css';</style>",
            "<style><![CDATA[rect{fill:u\\72l(a.svg)}]]></style>",
            "<image width=\"64\" height=\"64\"><set attributeName=\"href\" to=\"red.jpg\"/></image>",
            "<image width=\"64\" height=\"64\" href=\"data:image/svg+xml,%3Csvg/%3E\"/>",
        ]
        for body in bodies { XCTAssertThrowsError(try ImageEngine.load(svg(body)), body) }
        let entity = "<!DOCTYPE svg [<!ENTITY x SYSTEM \"\(image.absoluteString)\">]>"
        XCTAssertThrowsError(try ImageEngine.load(svg("<text>&x;</text>", prolog: entity)))
        XCTAssertThrowsError(try ImageEngine.load(svg("<rect/>", prolog: "<?xml-stylesheet href=\"a.css\"?>")))
    }

    func testOrdinarySVGsStillLoad() throws {
        let png = dir.appendingPathComponent("p.png")
        try ImageEngine.write(try XCTUnwrap(try XCTUnwrap(ImageEngine.context(width: 4, height: 4)).makeImage()), to: png, ext: "png")
        let data = try Data(contentsOf: png).base64EncodedString()
        let doctype =
            "<?xml version=\"1.0\"?><!DOCTYPE svg PUBLIC \"-//W3C//DTD SVG 1.1//EN\" \"http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd\" [<!ENTITY ns \"http://ns.adobe.com/a/\">]>"
        for (body, prolog) in [
            ("<image width=\"64\" height=\"64\" href=\"data:image/png;base64,\(data)\"/>", ""),
            ("<defs><linearGradient id=\"g\"/></defs><rect width=\"64\" height=\"64\" fill=\"url(#g)\"/>", ""),
            ("<defs><rect id=\"r\" width=\"9\" height=\"9\"/></defs><use xlink:href=\"#r\"/>", ""),
            ("<a href=\"https://example.com\"><rect width=\"64\" height=\"64\"/></a>", ""),
            ("<style>.a{fill:#f00}</style><rect class=\"a\" width=\"64\" height=\"64\"/>", doctype),
        ] { XCTAssertNoThrow(try ImageEngine.load(svg(body, prolog: prolog)), body) }
    }

    // MARK: Metadata

    private func pdfWithXMP() throws -> URL {
        let xmp = "<x:xmpmeta xmlns:x='adobe:ns:meta/'>endobj XMPMARK</x:xmpmeta>"
        let text = "BT /F1 12 Tf 10 50 Td (HELLO) Tj ET"
        let objects = [
            "<</Type/Catalog/Pages 2 0 R/Metadata 4 0 R>>", "<</Type/Pages/Kids[3 0 R]/Count 1>>",
            "<</Type/Page/Parent 2 0 R/MediaBox[0 0 100 100]/Contents 5 0 R/Resources<</Font<</F1 6 0 R>>>>/Annots[7 0 R]>>",
            "<</Type/Metadata/Subtype/XML/Length \(xmp.utf8.count)>>stream\n\(xmp)\nendstream",
            "<</Length \(text.utf8.count)>>stream\n\(text)\nendstream", "<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>",
            "<</Type/Annot/Subtype/Link/Rect[0 0 50 50]/A<</S/URI/URI(https://example.com)>>>>",
        ]
        var body = "%PDF-1.5\n", offsets: [Int] = []
        for (i, object) in objects.enumerated() { offsets.append(body.utf8.count); body += "\(i + 1) 0 obj\(object)\nendobj\n" }
        let start = body.utf8.count
        body += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n" + offsets.map { String(format: "%010d 00000 n \n", $0) }.joined()
        body += "trailer<</Size \(objects.count + 1)/Root 1 0 R>>\nstartxref\n\(start)\n%%EOF"
        return try put("\(UUID().uuidString).pdf", body)
    }

    func testPDFToolsRemoveXMP() throws {
        for output in [try Metadata.strip(pdfWithXMP()), try Metadata.write(pdfWithXMP(), values: ["title": "T"])] {
            XCTAssertNil(try Data(contentsOf: output).range(of: Data("XMPMARK".utf8)))
            let doc = try XCTUnwrap(PDFDocument(url: output))
            XCTAssertEqual(doc.pageCount, 1)
            XCTAssertEqual(doc.string?.trimmingCharacters(in: .whitespacesAndNewlines), "HELLO")
            XCTAssertEqual(doc.page(at: 0)?.annotations.count, 1)
        }
    }

    func testStripRemovesAudioCover() throws {
        try XCTSkipIf(Shell.which("ffmpeg") == nil)
        let song = dir.appendingPathComponent("s.mp3")
        try Shell.ffmpeg([
            "-f", "lavfi", "-i", "sine=d=1", "-i", jpeg("c.jpg").path, "-map", "0", "-map", "1", "-c:v", "copy",
            "-disposition:v", "attached_pic", song.path,
        ])
        XCTAssertTrue(try MediaEngine.probe(song).hasVideo)
        let clean = try MediaEngine.probe(Metadata.strip(song))
        XCTAssertFalse(clean.hasVideo)
        XCTAssertTrue(clean.hasAudio)
    }

    func testEditingManyFilesKeepsOtherFields() throws {
        let urls = try ["A", "B"].map { try jpeg("\($0).jpg", [kCGImagePropertyIPTCDictionary: [kCGImagePropertyIPTCObjectName: $0]]) }
        let tool = try XCTUnwrap(Tools.tool("metadata"))
        XCTAssertEqual(Set(tool.parameters(for: urls).map(\.defaultValue)), [""])
        _ = try tool.run(urls, params: ["title": "", "copyright": "Me"])
        for name in ["A", "B"] {
            let result = Metadata.readImage(dir.appendingPathComponent("\(name) edited.jpg"))
            XCTAssertEqual(result["title"], name)
            XCTAssertEqual(result["copyright"], "Me")
        }
    }

    func testClearingDateAndArtistClearsCopies() throws {
        let date = "2020:01:02 03:04:05"
        let photo = try jpeg(
            "p.jpg",
            [
                kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: date, kCGImagePropertyExifDateTimeDigitized: date],
                kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFDateTime: date, kCGImagePropertyTIFFArtist: "SECRETNAME"],
                kCGImagePropertyIPTCDictionary: [kCGImagePropertyIPTCByline: ["SECRETNAME"], kCGImagePropertyIPTCDateCreated: "20200102"],
            ])
        let cleared = try Metadata.write(photo, values: ["date": "", "artist": "", "title": "x"])
        let text = String(describing: ImageEngine.properties(cleared))
        for secret in ["SECRETNAME", "2020:01:02", "20200102"] { XCTAssertFalse(text.contains(secret), text) }
        // an untouched date keeps its copies
        let same = ImageEngine.properties(try Metadata.write(photo, values: ["date": date, "title": "y"], output: dir.appendingPathComponent("same.jpg")))
        XCTAssertEqual((same[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifDateTimeDigitized] as? String, date)
    }

    // MARK: Exports

    func testDelimitedExportNeutralizesFormulas() {
        for cell in ["=1+1", "@SUM(A1)", "+cmd|x", "-cmd|x", "\tx"] {
            XCTAssertEqual(Spreadsheet.formatDelimited([[cell]], separator: ","), "'\(cell)\n")
        }
        for cell in ["-5", "+3.2", "+39 02 1234", "-", "a=b", "-1.5E-3", "-1234.50 €", "-5\u{00A0}€", ""] {
            XCTAssertEqual(Spreadsheet.formatDelimited([[cell]], separator: ","), "\(cell)\n")
        }
        XCTAssertEqual(Spreadsheet.formatDelimited([["a\r\n=b"]], separator: ","), "\"a\r\n=b\"\n")
    }

    func testDocumentsDropScriptLinks() throws {
        func links(_ text: NSAttributedString) -> [String] {
            var found: [String] = []
            text.enumerateAttribute(.link, in: NSRange(location: 0, length: text.length)) { value, _, _ in
                if let value { found.append("\(value)") }
            }
            return found
        }
        let md = try put(
            "a.md", "[one](javascript:alert) [two](JavaScript:x) [three](data:text/html,x) [four](https://example.com) [five](mailto:a@example.com)")
        let text = try RichText.read(md)
        let kept = links(text)
        XCTAssertEqual(kept.count, 2, "\(kept)")
        XCTAssertTrue(kept.allSatisfy { $0.hasPrefix("https://example.com") || $0 == "mailto:a@example.com" }, "\(kept)")
        XCTAssertTrue(text.string.contains("one"))
        XCTAssertEqual(links(try RichText.read(put("a.html", "<a href=\"javascript:x\">one</a>"))), [])
    }

    func testCopyPathsQuotesControlCharacters() {
        let pasteboard = NSPasteboard(name: .init("rondo.tests.paths"))
        defer { pasteboard.releaseGlobally() }
        FileActions.copyPaths([URL(fileURLWithPath: "/tmp/a b.txt"), URL(fileURLWithPath: "/tmp/it's\nrm -rf x")], to: pasteboard)
        XCTAssertEqual(pasteboard.string(forType: .string), "/tmp/a b.txt\n$'/tmp/it\\'s\\x0arm -rf x'")
    }

    func testZippingKeepsQuarantine() throws {
        let mark = "0083;67000000;Safari;11111111-1111-1111-1111-111111111111"
        let folder = dir.appendingPathComponent("f")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let nested = try put("f/run.command", "x"), local = try put("b.txt", "x")
        func isMarked(_ url: URL) -> Bool { getxattr(url.path, "com.apple.quarantine", nil, 0, 0, 0) > 0 }
        XCTAssertFalse(isMarked(try Tools.zip([folder, local])))
        try Shell.run("/usr/bin/xattr", ["-w", "com.apple.quarantine", mark, nested.path])
        XCTAssertTrue(isMarked(try Tools.zip([local, folder])))
        XCTAssertTrue(isMarked(try Tools.zip([folder])))
    }

    // MARK: Limits

    func testCommandsCanBeStopped() throws {
        let start = Date()
        XCTAssertThrowsError(try Shell.run("/bin/sleep", ["5"], timeout: 0.3))
        XCTAssertThrowsError(try Shell.run("/bin/sleep", ["5"], watching: { throw ConversionError("full") })) {
            XCTAssertEqual($0.localizedDescription, "full")
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
        XCTAssertEqual(try Shell.run("/bin/echo", ["a"], timeout: 5), "a\n")
    }

    func testLowDiskSpaceStopsExtraction() {
        XCTAssertThrowsError(try Archive.checkSpace(dir, minimumFree: .max))
        XCTAssertNoThrow(try Archive.checkSpace(dir, minimumFree: 0))
    }

    func testFailedExtractionLeavesNoFolder() throws {
        let output = dir.appendingPathComponent("out")
        XCTAssertThrowsError(try Archive.convert(put("broken.zip", "not a zip"), to: "folder", output: output))
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
    }

    func testHugeImageIsRefused() throws {
        // a BMP header that declares 30,000 x 30,000 pixels
        func le(_ value: UInt32) -> [UInt8] { (0..<4).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) } }
        let header: [UInt8] =
            [0x42, 0x4D] + le(2_700_000_054) + le(0) + le(54) + le(40) + le(30_000) + le(30_000) + [1, 0, 24, 0] + [UInt8](repeating: 0, count: 24)
        let url = dir.appendingPathComponent("huge.bmp")
        try Data(header + [UInt8](repeating: 0, count: 1000)).write(to: url)
        XCTAssertThrowsError(try ImageEngine.load(url)) { XCTAssertTrue($0.localizedDescription.contains("500 megapixels"), "\($0)") }
    }

    func testDeepNestingIsRefused() {
        let depth = 200
        let xml = String(repeating: "<si>a", count: depth) + String(repeating: "</si>", count: depth)
        XCTAssertThrowsError(try XMLTextCollector.parse(Data(xml.utf8), interesting: ["si"]))
        XCTAssertEqual(try XMLTextCollector.parse(Data("<r><si>a<si>b</si></si></r>".utf8), interesting: ["si"]).map(\.text), ["ab", "b"])
    }

    func testLockedFilesInAnArchiveStillGetMarked() throws {
        let sub = dir.appendingPathComponent("payload/sub")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        let file = try put("payload/sub/run.command", "x")
        try Shell.run("/bin/chmod", ["+a", "everyone deny writeextattr,delete", file.path])
        try Shell.run("/bin/chmod", ["+a", "everyone deny delete_child,delete", sub.path])
        defer { _ = try? Shell.run("/bin/chmod", ["-R", "-N", dir.path]) }
        let tar = dir.appendingPathComponent("evil.tar")
        try Archive.create(from: dir.appendingPathComponent("payload"), to: tar, ext: "tar")
        try Shell.run("/usr/bin/xattr", ["-w", "com.apple.quarantine", "0083;67000000;Safari;", tar.path])
        let output = dir.appendingPathComponent("out")
        try Archive.convert(tar, to: "folder", output: output)
        XCTAssertGreaterThan(getxattr(output.appendingPathComponent("payload/sub/run.command").path, "com.apple.quarantine", nil, 0, 0, 0), 0)
    }

    func testFailedMarkingRemovesUnreadableFolders() throws {
        let sub = dir.appendingPathComponent("payload/sub")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        _ = try put("payload/sub/run.command", "x")
        let tar = dir.appendingPathComponent("evil.tar")
        // a folder that can be written but not listed: the files inside can't be found to mark them
        try FileManager.default.setAttributes([.posixPermissions: 0o300], ofItemAtPath: sub.path)
        try? Shell.run("/usr/bin/tar", ["-cf", tar.path, "-C", dir.path, "--no-recursion", "payload", "payload/sub", "payload/sub/run.command"])
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: sub.path)
        try Shell.run("/usr/bin/xattr", ["-w", "com.apple.quarantine", "0083;67000000;Safari;", tar.path])
        let output = dir.appendingPathComponent("out")
        defer { _ = try? Shell.run("/bin/chmod", ["-R", "u+rwX", dir.path]) }
        try? Archive.convert(tar, to: "folder", output: output)
        let file = output.appendingPathComponent("payload/sub/run.command").path
        XCTAssertTrue(access(file, F_OK) != 0 || getxattr(file, "com.apple.quarantine", nil, 0, 0, 0) > 0)
    }
}
