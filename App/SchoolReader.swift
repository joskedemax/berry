import PDFKit
import Vision

/// Reads the text of a PDF, line by line as it stands on the page. A row of a table comes out as one line,
/// whatever order the file keeps its pieces in. A page that is only a picture (a scan) is read off the picture.
/// Everything happens on the phone.
enum SchoolReader {
    static func text(of url: URL) async -> String? {
        await Task.detached(priority: .userInitiated) { () -> String? in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let pdf = PDFDocument(url: url) else { return nil }
            var pages: [String] = []
            for n in 0..<min(pdf.pageCount, 40) {
                guard let page = pdf.page(at: n) else { continue }
                let written = written(page)
                pages.append(written.filter(\.isLetter).count >= 40 ? written : seen(page))
            }
            return pages.joined(separator: "\n")
        }.value
    }

    /// Pieces of text with where they stand, put back into lines: top to bottom, and left to right on a line.
    private static func lines(_ pieces: [(box: CGRect, text: String)], topIsHigh: Bool) -> String {
        let sorted = pieces.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
            .sorted { topIsHigh ? $0.box.midY > $1.box.midY : $0.box.midY < $1.box.midY }
        var rows: [[(box: CGRect, text: String)]] = []
        for piece in sorted {
            if let last = rows.last?.last, abs(last.box.midY - piece.box.midY) < max(last.box.height, piece.box.height) * 0.5 {
                rows[rows.count - 1].append(piece)
            } else {
                rows.append([piece])
            }
        }
        return rows.map { $0.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: "   ") }.joined(separator: "\n")
    }

    private static func written(_ page: PDFPage) -> String {
        guard let all = page.selection(for: page.bounds(for: .mediaBox)) else { return page.string ?? "" }
        let pieces = all.selectionsByLine().compactMap { line in line.string.map { (box: line.bounds(for: page), text: $0) } }
        return pieces.isEmpty ? page.string ?? "" : lines(pieces, topIsHigh: true)
    }

    private static func seen(_ page: PDFPage) -> String {
        let box = page.bounds(for: .mediaBox), scale = min(3, 2600 / max(box.width, box.height, 1))
        let picture = page.thumbnail(of: CGSize(width: box.width * scale, height: box.height * scale), for: .mediaBox)
        guard let image = picture.cgImage else { return "" }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["nl-NL", "en-US"]
        request.usesLanguageCorrection = true
        try? VNImageRequestHandler(cgImage: image).perform([request])
        let pieces = (request.results ?? []).compactMap { found in found.topCandidates(1).first.map { (box: found.boundingBox, text: $0.string) } }
        return lines(pieces, topIsHigh: true)
    }
}
