import ImageIO
import XCTest

@testable import RondoCore

/// Archives and documents from the internet: they keep their quarantine and can't read files outside themselves.
final class UntrustedFileTests: XCTestCase {
    private var dir: URL!
    private let quarantine = "0083;67000000;Safari;11111111-1111-1111-1111-111111111111"

    override func setUpWithError() throws { dir = try TempDir.make() }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: dir) }

    private func quarantineValue(_ url: URL) -> String? {
        try? Shell.run("/usr/bin/xattr", ["-p", "com.apple.quarantine", url.path]).trimmingCharacters(in: .newlines)
    }

    /// `payload/run.command` (read-only, like a file an attacker would try) packed as `ext`.
    private func archive(_ ext: String, quarantined: Bool = true) throws -> URL {
        let folder = dir.appendingPathComponent("payload")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("run.command")
        try "echo hi".write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: file.path)
        let output = dir.appendingPathComponent("download.\(ext)")
        if ext == "gz" {
            try Shell.run("/bin/sh", ["-c", "/usr/bin/gzip -c \"$0\" > \"$1\"", file.path, output.path])
        } else {
            try Archive.create(from: folder, to: output, ext: ext)
        }
        if quarantined { try Shell.run("/usr/bin/xattr", ["-w", "com.apple.quarantine", quarantine, output.path]) }
        return output
    }

    func testExtractingKeepsQuarantineOnEveryFile() throws {
        for (ext, path) in [("tar.gz", "payload/run.command"), ("tar", "payload/run.command"), ("zip", "payload/run.command"), ("gz", "download")] {
            let out = dir.appendingPathComponent("out-\(ext)")
            try Archive.convert(archive(ext), to: "folder", output: out)
            let file = out.appendingPathComponent(path)
            XCTAssertEqual(quarantineValue(file), quarantine, ext)
            if ext == "tar" {
                XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int, 0o555)
            }
        }
    }

    func testRepackingKeepsQuarantine() throws {
        let out = dir.appendingPathComponent("repacked.zip")
        try Archive.convert(archive("tar.gz"), to: "zip", output: out)
        XCTAssertEqual(quarantineValue(out), quarantine)
    }

    func testLocalArchivesAreNotQuarantined() throws {
        let out = dir.appendingPathComponent("local")
        try Archive.convert(archive("tar", quarantined: false), to: "folder", output: out)
        XCTAssertNil(quarantineValue(out.appendingPathComponent("payload/run.command")))
    }

    func testEPUBCannotReadOutsideItself() throws {
        let secret = dir.appendingPathComponent("secret.txt")
        try "TOPSECRET".write(to: secret, atomically: true, encoding: .utf8)
        let up = String(repeating: "../", count: 20)
        XCTAssertFalse(try epubHTML(href: up + secret.path.dropFirst()).contains("TOPSECRET"))
        XCTAssertFalse(try epubHTML(href: "link.xhtml", link: secret).contains("TOPSECRET"))
        XCTAssertTrue(try epubHTML(href: "ok.xhtml").contains("CHAPTER"))
    }

    func testXLSXCannotReadOutsideItself() throws {
        let sheet = "<worksheet><sheetData><row><c r=\"A1\" t=\"inlineStr\"><is><t>TOPSECRET</t></is></c></row></sheetData></worksheet>"
        let secret = dir.appendingPathComponent("secret.xml")
        try sheet.write(to: secret, atomically: true, encoding: .utf8)
        let book = dir.appendingPathComponent("evil.xlsx")
        try Zip.write(
            [
                ("xl/workbook.xml", Data("<workbook><sheets><sheet name=\"S\" r:id=\"r1\"/></sheets></workbook>".utf8)),
                (
                    "xl/_rels/workbook.xml.rels",
                    Data(
                        "<Relationships><Relationship Id=\"r1\" Target=\"\(String(repeating: "../", count: 20) + secret.path.dropFirst())\"/></Relationships>"
                            .utf8)
                ),
            ], to: book)
        XCTAssertThrowsError(try OOXML.readXLSX(book))
    }

    private func epubHTML(href: String, link: URL? = nil) throws -> String {
        let root = dir.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("META-INF"), withIntermediateDirectories: true)
        func put(_ name: String, _ text: String) throws {
            try text.write(to: root.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        try put("META-INF/container.xml", "<container><rootfile full-path=\"book.opf\"/></container>")
        try put("book.opf", "<package><item id=\"c\" href=\"\(href)\"/><itemref idref=\"c\"/></package>")
        try put("ok.xhtml", "<body>CHAPTER</body>")
        if let link {
            try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("link.xhtml"), withDestinationURL: link)
        }
        let epub = dir.appendingPathComponent("\(UUID().uuidString).epub")
        try Shell.run("/usr/bin/zip", ["-qry", epub.path, "."], cwd: root)
        return try EPUB.html(from: epub)
    }
}

/// Names and numbers chosen by whoever made the file.
final class HostileInputTests: XCTestCase {
    private var dir: URL!
    override func setUpWithError() throws { dir = try TempDir.make() }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: dir) }

    private func file(_ name: String) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try "x".write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func testZipToolTreatsNamesAsFiles() throws {
        let canary = dir.appendingPathComponent("canary")
        let names = ["-T", "-TTtouch canary #", "a.txt"]
        let zip = try Tools.zip(names.map(file))
        XCTAssertEqual(Set(try Archive.list(zip)), Set(names))
        XCTAssertFalse(FileManager.default.fileExists(atPath: canary.path))
    }

    func testZipToolDoesNotPackWhatALinkPointsTo() throws {
        let secret = try file("secret.txt")
        let folder = dir.appendingPathComponent("received")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("link"), withDestinationURL: secret)
        let zip = try Tools.zip([folder, try file("b.txt")])
        XCTAssertTrue(try Shell.run("/usr/bin/zipinfo", [zip.path]).split(separator: "\n").contains { $0.hasPrefix("l") && $0.hasSuffix("link") })
    }

    func testRedactingDropsMetadata() throws {
        let photo = dir.appendingPathComponent("p.jpg")
        let ctx = try XCTUnwrap(ImageEngine.context(width: 40, height: 40))
        let gps = [kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 45.0, kCGImagePropertyGPSLatitudeRef: "N"]] as [CFString: Any]
        try ImageEngine.write(try XCTUnwrap(ctx.makeImage()), to: photo, ext: "jpg", quality: 0.9, metadata: gps)
        XCTAssertNotNil(ImageEngine.properties(photo)[kCGImagePropertyGPSDictionary])
        var edit = PhotoEdit()
        edit.shapes = [.init(kind: .blackout, rect: CGRect(x: 0, y: 0, width: 0.5, height: 0.5))]
        XCTAssertNil(ImageEngine.properties(try PhotoEditor.apply(edit, to: photo))[kCGImagePropertyGPSDictionary])
    }

    func testTarTreatsNamesAsFiles() throws {
        for name in ["@evil", "-evil"] {
            let out = dir.appendingPathComponent("\(name).tar")
            try Archive.create(from: file(name), to: out, ext: "tar")
            XCTAssertEqual(try Archive.list(out), ["./" + name])
        }
    }

    func testExtremeNumbersDoNotCrash() throws {
        XCTAssertNil(Subtitles.time("1e300:00"))
        XCTAssertNil(Subtitles.time("inf:00"))
        XCTAssertEqual(OOXML.columnIndex("XFD1"), 16383)
        XCTAssertEqual(OOXML.columnIndex(String(repeating: "Z", count: 40)), 16383)
        XCTAssertThrowsError(try OOXML.render([], size: CGSize(width: 1e30, height: 10)))

        let row =
            "<table:table-row table:number-rows-repeated=\"-5\"><table:table-cell table:number-columns-repeated=\"-1\"><text:p>v</text:p></table:table-cell></table:table-row>"
        let ods = dir.appendingPathComponent("a.ods")
        try Zip.write([("content.xml", Data("<office><table:table table:name=\"S\">\(row)</table:table></office>".utf8))], to: ods)
        XCTAssertEqual(try Spreadsheet.readODS(ods).first?.rows, [["v"]])
    }

    func testOutputNeverReusesADanglingSymlink() throws {
        try FileManager.default.createSymbolicLink(atPath: dir.appendingPathComponent("a.pdf").path, withDestinationPath: "/nonexistent/x")
        XCTAssertEqual(OutputNamer.unique(in: dir, base: "a", ext: "pdf").lastPathComponent, "a 2.pdf")
    }
}
