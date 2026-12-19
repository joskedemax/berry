import AppKit
// Makes the app icon from the brand's own app icons: the sun on a string.
// Day for a light Home Screen, night for a dark one, and one in greys for a tinted one.
// usage: swift tools/icon.swift <folder with app-icon-day.png and app-icon-night.png> <appiconset folder>
let from = CommandLine.arguments[1], to = CommandLine.arguments[2], side = 1024

func pixels(_ name: String) -> CGContext {
    let image = NSImage(contentsOfFile: from + "/" + name)!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    // No see-through corners: an app icon is a full square.
    let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    return context
}

func save(_ context: CGContext, _ name: String) {
    let data = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: to + "/" + name))
}

let day = pixels("app-icon-day.png")
save(day, "icon-day.png")
save(pixels("app-icon-night.png"), "icon-night.png")

// Tinted: the iPhone lays its own color over greys. The sun is the brightest, the string stays behind it.
let tinted = pixels("app-icon-day.png"), bytes = tinted.data!.bindMemory(to: UInt8.self, capacity: side * side * 4)
for i in 0..<(side * side) {
    let r = Double(bytes[i * 4]), b = Double(bytes[i * 4 + 2])
    let sun = min(1, max(0, (r - b) / 200)), string = min(1, max(0, (228 - r) / 208)) * (1 - sun)
    let grey = UInt8(min(255, sun * 255 + string * 120))
    bytes[i * 4] = grey; bytes[i * 4 + 1] = grey; bytes[i * 4 + 2] = grey
}
save(tinted, "icon-tinted.png")
print("made")
