import Foundation

/// Finds references from an SVG to anything outside itself. AppKit follows them, so a received SVG could
/// pull a local picture into the converted image. Whatever can't be checked counts as external.
final class SVGReferences: NSObject, XMLParserDelegate {
    private var isExternal = false
    private var styleDepth = 0
    private var css = ""

    static func hasExternalReference(_ svg: Data) -> Bool {
        if declaresExternalEntity(svg) { return true }
        let checker = SVGReferences()
        let parser = XMLParser(data: svg)
        parser.delegate = checker
        return !parser.parse() || checker.isExternal
    }

    /// XMLParser doesn't report these, so look at the text. Without the zero bytes UTF-16 reads like ASCII.
    private static func declaresExternalEntity(_ svg: Data) -> Bool {
        String(decoding: svg.filter { $0 != 0 }, as: UTF8.self).components(separatedBy: "<!ENTITY").dropFirst().contains { declaration in
            let head = declaration.prefix { $0 != ">" }
            return head.contains("SYSTEM") || head.contains("PUBLIC")
        }
    }

    private static func local(_ name: String) -> String { (name.split(separator: ":").last.map(String.init) ?? name).lowercased() }

    /// "#id" or an embedded picture or font. Embedded SVG and HTML could hold references of their own.
    private static func isInternal(_ reference: String) -> Bool {
        let value = reference.trimmingCharacters(in: CharacterSet(charactersIn: " \t\r\n'\"")).lowercased()
        guard value.hasPrefix("data:") else { return value.isEmpty || value.hasPrefix("#") }
        let type = value.prefix { $0 != "," }
        return !["svg", "xml", "html"].contains { type.contains($0) }
    }

    private static func isSafeCSS(_ css: String) -> Bool {
        let text = css.lowercased()
        guard !text.contains("\\"), !text.contains("@import") else { return false }
        return text.components(separatedBy: "url(").dropFirst().allSatisfy { isInternal(String($0.prefix { $0 != ")" })) }
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        let element = Self.local(name)
        if element == "style" { styleDepth += 1 }
        if ["script", "iframe", "object", "embed"].contains(element) { isExternal = true }
        for (key, value) in attributes {
            switch Self.local(key) {
            case "href": if element != "a", !Self.isInternal(value) { isExternal = true }
            case "src", "srcset", "srcdoc", "poster", "base": isExternal = true
            case "attributename": if Self.local(value) == "href" { isExternal = true }
            case "style": if !Self.isSafeCSS(value) { isExternal = true }
            default: if value.lowercased().contains("url("), !Self.isSafeCSS(value) { isExternal = true }
            }
        }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        guard Self.local(name) == "style" else { return }
        styleDepth -= 1
        if !Self.isSafeCSS(css) { isExternal = true }
        css = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { if styleDepth > 0 { css += string } }
    func parser(_ parser: XMLParser, foundCDATA block: Data) { if styleDepth > 0 { css += String(decoding: block, as: UTF8.self) } }

    func parser(_ parser: XMLParser, foundProcessingInstructionWithTarget target: String, data: String?) {
        if target.lowercased() == "xml-stylesheet" { isExternal = true }
    }

    // Illustrator declares its namespaces as entities; anything else could hide markup.
    func parser(_ parser: XMLParser, foundInternalEntityDeclarationWithName name: String, value: String?) {
        if value?.hasPrefix("http") != true || value?.contains("<") == true { isExternal = true }
    }
}
