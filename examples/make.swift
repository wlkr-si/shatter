import AppKit
import CoreImage.CIFilterBuiltins

let ink = 0x20232d, grey = 0x747782, rule = 0xe7e8ed, white = 0xffffff, green = 0x147963
let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

func color(_ n: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(n >> 16) / 255, green: CGFloat(n >> 8 & 255) / 255, blue: CGFloat(n & 255) / 255, alpha: 1)
}

func box(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: Int, _ r: Int = 0) {
    color(c).setFill()
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: CGFloat(r), yRadius: CGFloat(r)).fill()
}

func label(_ s: String, _ x: Int, _ y: Int, _ size: CGFloat = 21, _ c: Int = ink, _ weight: NSFont.Weight = .regular, mono: Bool = false) {
    let font = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: weight) : NSFont.systemFont(ofSize: size, weight: weight)
    (s as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [.font: font, .foregroundColor: color(c)])
}

func picture(_ name: String, _ bg: Int, _ draw: () -> Void) throws {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1200, pixelsHigh: 800, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!.cgContext
    context.translateBy(x: 0, y: 800)
    context.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    box(0, 0, 1200, 800, bg)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name + ".png"))
}

try picture("dashboard", white) {
    box(0, 0, 1200, 82, 0x142f29)
    label("Fieldnote", 48, 22, 30, white, .bold)
    for (i, tab) in ["Overview", "Orders", "Products", "Customers"].enumerated() {
        label(tab, 304 + i * 146, 29, 20, i == 0 ? white : 0xa7bfb8, .medium)
    }
    box(304, 78, 88, 4, 0xb3f2ab)
    label("Nora Vale", 1050, 29, 20, white)
    label("Sales overview", 48, 124, 40, ink, .bold)
    box(901, 125, 251, 48, 0xf1f4f3, 12)
    label("Dec 1 – 24, 2026    ⌄", 926, 137, 20, ink, .medium)
    for (i, row) in [("Net sales", "$42,816", "↑ 18.6%"), ("Orders", "1,342", "↑ 12.1%"), ("Average order", "$31.90", "↑ 5.8%")].enumerated() {
        let x = 48 + i * 374
        box(x, 223, 355, 144, 0xf3f6f4, 18)
        label(row.0, x + 24, 245, 21, grey)
        label(row.1, x + 22, 282, 42, ink, .semibold)
        label(row.2, x + 247, 300, 20, green, .medium)
    }
    label("Orders by day", 48, 421, 26, ink, .semibold)
    for i in 0...3 {
        label(String(90 - i * 30), 48, 475 + i * 76, 18, grey)
        box(100, 486 + i * 76, 1050, 1, rule)
    }
    for (i, n) in [32,42,38,56,47,39,60,54,64,41,51,60,62,67,48,52,59,80,83,72,54,47,66,68].enumerated() {
        let h = n * 76 / 30
        box(105 + i * 44, 714 - h, 29, h, i == 18 ? 0xff8756 : green, 6)
        if i % 4 == 0 { label("Dec \(i + 1)", 100 + i * 44, 734, 17, grey) }
    }
}

try picture("chat", white) {
    box(0, 0, 282, 800, 0x292342)
    label("Paper Kite", 28, 26, 28, white, .bold)
    label("Channels", 28, 117, 18, 0xb7adce, .semibold)
    box(13, 209, 256, 47, 0x6252ad, 9)
    for (i, topic) in ["general", "print-shop", "packing", "weekend"].enumerated() {
        label("#   " + topic, 28, 164 + 56 * i, 22, i == 1 ? white : 0xd8d2e7)
    }
    label("#  print-shop", 324, 26, 29, ink, .bold)
    box(282, 85, 918, 1, rule)
    let messages = [
        ("Nora Vale", "NV", "9:12", "Can we send the winter proofs to the printer today?", 0xffd8bc),
        ("Jules Port", "JP", "9:16", "Yes! I put the new covers in https://example.com/proofs", 0xdcd4ff),
        ("Ari Reed", "AR", "9:23", "Send a copy to ari@example.com and nora@example.com.", 0xb3ead6),
        ("Jules Port", "JP", "9:25", "Do you have a number for the courier?", 0xdcd4ff),
        ("Nora Vale", "NV", "9:31", "Call (202) 555-0148. They close at four.", 0xffd8bc)
    ]
    for (i, m) in messages.enumerated() {
        let y = 128 + i * 110
        box(324, y, 60, 60, m.4, 19)
        label(m.1, 339, y + 16, 20, ink, .bold)
        label(m.0, 404, y, 22, ink, .bold)
        label(m.2 + " AM", 544, y + 4, 17, grey)
        label(m.3, 404, y + 35, 23)
    }
    box(320, 689, 842, 76, rule, 17)
    box(322, 691, 838, 72, white, 15)
    label("＋    Message #print-shop", 342, 713, 22, grey)
    box(1094, 702, 52, 50, 0x6252ad, 14)
    label("↑", 1110, 707, 30, white, .bold)
}

try picture("code", 0x191c25) {
    box(0, 0, 1200, 68, 0x10121a)
    box(0, 0, 258, 68, 0x222631)
    box(0, 0, 258, 3, 0x9d89ff)
    label("TS    client.ts    ×", 23, 20, 21, white, .medium, mono: true)
    label("TS    index.ts", 290, 20, 21, 0x969eb9, .regular, mono: true)
    label("studio    ›    src    ›    client.ts", 36, 92, 19, 0x989fb6)
    let lines = [
        "import { Studio } from \"./studio\"", "", "const client = new Studio({",
        "  endpoint: \"https://example.com/api\",", "  token: \"sk-live-FAKE1234567\",",
        "  host: \"192.0.2.48\",", "})", "", "export async function printProof(id: string) {",
        "  const file = await client.fetch(id)", "  return file.print({ copies: 2 })", "}"
    ]
    box(0, 318, 1200, 42, 0x282d3b)
    for (i, line) in lines.enumerated() {
        let y = 155 + 42 * i
        label(String(format: "%2d", i + 1), 40, y, 24, 0x808aa4, .regular, mono: true)
        let parts = line.components(separatedBy: "\"")
        label(parts[0], 111, y, 24, 0xd7e0fa, .regular, mono: true)
        if parts.count > 1 {
            label("\"" + parts[1] + "\"" + parts[2], 111 + Int((parts[0] as NSString).size(withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: 24, weight: .regular)]).width.rounded()), y, 24, 0xa5dc99, .regular, mono: true)
        }
        for term in ["import", "const", "export async function", "return"] where line.trimmingCharacters(in: .whitespaces).hasPrefix(term) {
            label(term, line.hasPrefix(" ") ? 140 : 111, y, 24, 0xc69bff, .regular, mono: true)
        }
    }
    box(0, 748, 1200, 52, 0x303448)
    label("⑂  main", 29, 762, 19, white)
    label("Ln 5, Col 10         UTF-8         TypeScript", 787, 762, 19, white)
}

try picture("settings", 0xf6f6f8) {
    box(0, 0, 311, 800, 0xe9e9ed)
    label("Preferences", 35, 39, 30, ink, .bold)
    box(18, 135, 275, 52, 0x2868df, 11)
    for (i, tab) in ["Account", "Notifications", "Appearance", "Integrations", "Privacy"].enumerated() {
        label(tab, 38, 147 + 64 * i, 23, i == 0 ? white : ink, .medium)
    }
    label("Account", 368, 39, 32, ink, .bold)
    box(364, 127, 775, 143, white, 20)
    box(395, 153, 90, 90, 0xe2e7ff, 45)
    label("NV", 416, 178, 32, 0x3a53b3, .semibold)
    label("Nora Vale", 511, 160, 28, ink, .semibold)
    label("nora@example.com", 511, 202, 23, grey)
    label("Edit", 1055, 184, 22, 0x2868df, .medium)
    label("Sync", 370, 329, 24, ink, .semibold)
    box(364, 380, 775, 264, white, 20)
    for (i, tab) in ["Sync on this Mac", "Include large attachments", "Notify me when a sync finishes"].enumerated() {
        let y = 380 + i * 88
        if i > 0 { box(396, y, 710, 1, rule) }
        label(tab, 396, y + 29, 23)
        box(1044, y + 25, 64, 38, i == 1 ? 0xccccd2 : 0x30b963, 19)
        box(i == 1 ? 1047 : 1073, y + 28, 32, 32, white, 16)
    }
    label("Last synced today at 9:41 AM", 373, 665, 20, grey)
}

try picture("receipt", 0xe7e5e0) {
    box(226, 30, 748, 748, 0xdedbd4, 8)
    box(226, 26, 748, 748, white, 8)
    label("Fold & Grain", 283, 76, 38, ink, .bold)
    box(799, 82, 110, 43, 0xe0f4e9, 21)
    label("Paid", 833, 91, 20, green, .semibold)
    label("Receipt  #FG-2048", 285, 147, 23, ink, .medium)
    label("Dec 18, 2026", 754, 147, 23, grey)
    box(285, 211, 625, 2, rule)
    for (i, line) in [("Linen notebook   ×  2", "48.00"), ("Pocket calendar", "16.00"), ("Ground shipping", "6.00"), ("Tax", "5.60")].enumerated() {
        label(line.0, 285, 250 + i * 56, 23)
        label(String(repeating: " ", count: 5 - line.1.count) + line.1, 836, 250 + i * 56, 23, ink, .regular, mono: true)
    }
    box(285, 493, 625, 2, rule)
    label("Total", 285, 522, 30, ink, .bold)
    label("$75.60", 810, 522, 30, ink, .bold)
    label("Card ending in 4242", 285, 629, 21, grey)
    label("Sent to jules@example.com", 285, 676, 21, grey)
}

try picture("qr", white) {
    let code = CIFilter.qrCodeGenerator()
    code.message = Data("https://example.com/fieldnote".utf8)
    let image = code.outputImage!
    let extent = image.extent
    let context = NSGraphicsContext.current!.cgContext
    context.interpolationQuality = .none
    let pixels = CIContext().createCGImage(image, from: extent)!
    context.saveGState()
    context.translateBy(x: 600, y: 400)
    context.scaleBy(x: 1, y: -1)
    let side = extent.width * 16
    context.draw(pixels, in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
    context.restoreGState()
}
