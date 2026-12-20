import AppKit
// Makes two example school calendars to try the reader on: one with real text, one that is only a picture (a scan).
// usage: swift tools/schoolpdf.swift <folder>
let folder = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
let rows: [(String, String)] = [
    ("ma 01/02/2027", "Instapdag nieuwe kleuters"),
    ("vr 05/02/2027", "Carnaval op school"),
    ("08/02 - 14/02", "Krokusvakantie"),
    ("wo 24/02/2027", "Pedagogische studiedag (vrijaf)"),
    ("di 09/03/2027", "Schoolfotograaf"),
    ("do 18/03/2027", "Oudercontact lagere school"),
    ("ma 22/03 - vr 26/03", "Zeeklassen 4de leerjaar"),
    ("29/03 - 11/04", "Paasvakantie"),
    ("vr 30/04/2027", "Facultatieve verlofdag"),
    ("do 06/05 en vr 07/05", "Hemelvaart"),
    ("za 29/05/2027", "Schoolfeest"),
    ("di 15/06/2027", "Schoolreis lagere school"),
    ("wo 30/06/2027", "Laatste schooldag, einde om 12u00"),
]
func draw(_ context: CGContext) {
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let title = [NSAttributedString.Key.font: NSFont.boldSystemFont(ofSize: 20)], plain = [NSAttributedString.Key.font: NSFont.systemFont(ofSize: 12)]
    ("Basisschool Het Voorbeeld" as NSString).draw(at: CGPoint(x: 60, y: 770), withAttributes: title)
    ("Schoolkalender 2026-2027, tweede en derde trimester" as NSString).draw(at: CGPoint(x: 60, y: 745), withAttributes: plain)
    ("De lessen starten om 8.30 uur en eindigen om 15.30 uur. Op woensdag tot 12.05 uur." as NSString).draw(at: CGPoint(x: 60, y: 725), withAttributes: plain)
    // The words are drawn first and the dates after, as a table often keeps them.
    for (n, row) in rows.enumerated() { (row.1 as NSString).draw(at: CGPoint(x: 230, y: 680 - Double(n) * 26), withAttributes: plain) }
    for (n, row) in rows.enumerated() { (row.0 as NSString).draw(at: CGPoint(x: 60, y: 680 - Double(n) * 26), withAttributes: plain) }
}
let page = CGRect(x: 0, y: 0, width: 595, height: 842)
var box = page
let written = CGContext(URL(fileURLWithPath: folder + "/school-text.pdf") as CFURL, mediaBox: &box, nil)!
written.beginPDFPage(nil); draw(written); written.endPDFPage(); written.closePDF()

let scale = 2.0
let bitmap = CGContext(data: nil, width: Int(595 * scale), height: Int(842 * scale), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
bitmap.setFillColor(CGColor(gray: 1, alpha: 1)); bitmap.fill(CGRect(x: 0, y: 0, width: 595 * scale, height: 842 * scale))
bitmap.scaleBy(x: scale, y: scale); draw(bitmap)
let scan = CGContext(URL(fileURLWithPath: folder + "/school-scan.pdf") as CFURL, mediaBox: &box, nil)!
scan.beginPDFPage(nil); scan.draw(bitmap.makeImage()!, in: page); scan.endPDFPage(); scan.closePDF()
print("made")
