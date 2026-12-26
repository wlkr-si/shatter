import AppKit

guard CommandLine.arguments.count == 3 else { fatalError("Choose a new folder ending in .noindex and either new or tuning") }
let sample = CommandLine.arguments[2]
guard sample == "new" || sample == "tuning" else { fatalError("Choose new or tuning") }
let root = URL(fileURLWithPath: CommandLine.arguments[1])
guard root.pathExtension == "noindex" else { fatalError("Choose a new folder ending in .noindex") }
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)

struct Label {
    let text: String
    let x: Int
    let y: Int
}

struct Page {
    var name: String
    var size: Int
    var face: String
    var dark = false
    var faint = false
    var grid = false
    var labels = [Label]()
    var truth = ""
    var cells = [Int]()
    var step: Int { size * 3 / 2 }

    mutating func lines(_ lines: [String], _ x: Int = 32, _ y: Int = 24, target: String? = nil) {
        var top = y
        for line in lines {
            if !line.isEmpty { labels.append(Label(text: line, x: x, y: top)) }
            top += step
        }
        if !truth.isEmpty { truth += "\n\n" }
        truth += target ?? lines.joined(separator: "\n")
    }

    mutating func rows(_ rows: [[String]], _ edges: [Int]) {
        cells = edges
        for (i, row) in rows.enumerated() {
            for (j, value) in row.enumerated() where !value.isEmpty {
                labels.append(Label(text: value, x: edges[j] + 14, y: 24 + i * (step + 14)))
            }
        }
        truth = rows.map { $0.joined(separator: "\t") }.joined(separator: "\n")
    }

    func draw(_ scale: Int) throws {
        let font = NSFont(name: face, size: CGFloat(size))!
        let ink = NSColor(white: dark ? 0.95 : faint ? 0.74 : 0.12, alpha: 1)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
        let right = labels.map { $0.x + Int(ceil(($0.text as NSString).size(withAttributes: attrs).width)) }.max()!
        let width = max(right + 32, (cells.last ?? 0) + 20)
        let height = labels.map(\.y).max()! + step + 26
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width * scale, pixelsHigh: height * scale, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let ctx = NSGraphicsContext(bitmapImageRep: bitmap)!.cgContext
        ctx.translateBy(x: 0, y: CGFloat(height * scale))
        ctx.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSColor(white: dark ? 0.12 : 1, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        if grid {
            NSColor(white: 0.6, alpha: 1).setFill()
            let n = truth.split(separator: "\n").count
            for x in cells { NSRect(x: x, y: 16, width: 1, height: (step + 14) * n).fill() }
            for i in 0...n {
                NSRect(x: cells.first!, y: 16 + i * (step + 14), width: cells.last! - cells.first!, height: 1).fill()
            }
        }
        for label in labels { (label.text as NSString).draw(at: NSPoint(x: label.x, y: label.y), withAttributes: attrs) }
        NSGraphicsContext.restoreGraphicsState()
        let url = root.appendingPathComponent("\(name)-\(scale)x")
        try bitmap.representation(using: .png, properties: [:])!.write(to: url.appendingPathExtension("png"))
        try truth.write(to: url.appendingPathExtension("txt"), atomically: true, encoding: .utf8)
    }
}

func fresh(_ kind: String) -> Page {
    var p = Page(name: "\(kind)-new", size: 17, face: "HelveticaNeue")
    switch kind {
    case "ruled":
        p.grid = true
        p.rows([["City", "Museum", "Opens"], ["Vienna", "Galleries", "10:30"], ["Denver", "Glass", "09:00"],
                ["Lisbon", "History", "10:15"], ["York", "Railway", "11:00"]], [22, 175, 371, 495])
    case "plain":
        p.face = "Georgia"
        p.rows([["Part", "Size", "Bay", "Stock", "Shelf"], ["Bolt", "M6", "West", "115", "C"],
                ["Clip", "M8", "North", "40", "D"], ["Plate", "", "South", "900", "K"]], [15, 144, 268, 389, 514, 615])
    case "invoice":
        p.rows([["Description", "Count", "Subtotal"], ["Studio hire", "11", "$880.00"], ["Sound booth", "2", "$110.00"],
                ["Lunch delivery", "5", "$100.00"], ["Balance due", "", "$1090.00"]], [32, 305, 459, 632])
    case "python":
        p.face = "Monaco"
        p.dark = true
        p.lines(["from pathlib import Path", "", "def load(path):", "    if Path(path).exists():", "        return Path(path).read_text()", "    return None"])
    case "swift":
        p.face = "Menlo"
        p.dark = true
        p.lines(["let cities = [\"Boston\", \"Denver\"]", "for city in cities {", "    let name = city.lowercased()", "    print(name)", "}"])
    case "javascript":
        p.face = "Monaco"
        p.lines(["const seats = [4, 8, 12];", "const prices = seats.map(n => {", "  const fee = n * 15;", "  return fee + 2;", "});"])
    case "terminal":
        p.face = "Menlo"
        p.size = 14
        p.dark = true
        p.lines(["$ ls notes", "agenda.md", "holiday.txt", "$ cat notes/agenda.md", "  Walk to the square", "  Look for a red flag"])
    case "two", "three":
        p.face = "Palatino-Roman"
        let columns = [["In winter the light", "fades behind the", "hills well before", "we arrive home."],
                       ["The cafe across", "the square stays", "open every night", "until eleven."],
                       ["We order soup", "and warm bread", "while we wait for", "our friends."]]
        for (i, lines) in columns.prefix(kind == "two" ? 2 : 3).enumerated() {
            p.lines(lines, 26 + 228 * i, 20 + i * 5, target: lines.joined(separator: " "))
        }
    case "list":
        p.lines(["• Refill the kettle", "• Find the sugar", "• Check the time", "• Pour the water", "• Wait four minutes"])
    case "chat":
        p.dark = true
        p.lines(["Ash: Have you seen the keys?", "Fran: By the stove.", "Ash: Just checked.", "Fran: Try the green bowl.", "Ash: Found them!"])
    case "form":
        p.face = "AvenirNext-Medium"
        p.rows([["Guest name", "Reed Lake"], ["Room", "408"], ["Floor", "4"], ["Breakfast", "Included"],
                ["Late checkout", "No"], ["Address", "12 South Road"]], [18, 287, 535])
    case "mixed":
        p.lines(["Please enter through gate seven.", "Bitte zeigen Sie Ihre Karte.", "入口は右側です。", "Próxima parada, estación central."])
    case "rtl":
        p.size = 22
        p.lines(["يفتح المتحف أبوابه", "كل يوم من الساعة العاشرة", "حتى الساعة الخامسة"], target: "يفتح المتحف أبوابه كل يوم من الساعة العاشرة حتى الساعة الخامسة")
    case "tiny", "faint", "prose":
        p.face = kind == "tiny" ? "Verdana" : "TimesNewRomanPSMT"
        if kind == "tiny" { p.size = 10 }
        p.faint = kind == "faint"
        p.lines(["At low tide the footpath turns", "west to follow the sand dunes", "beside the bay.", "", "Watch for nesting birds", "along the shoreline."],
                target: "At low tide the footpath turns west to follow the sand dunes beside the bay.\n\nWatch for nesting birds along the shoreline.")
    case "link":
        p.lines(["Download https://example.net/library/", "catalogue/issue-38.pdf"], target: "Download https://example.net/library/catalogue/issue-38.pdf")
    case "email":
        p.lines(["Send questions to visitors+desk@", "museum.example.net"], target: "Send questions to visitors+desk@museum.example.net")
    case "hyphen":
        p.lines(["A small group of volun-", "teers is repairing the foot-", "bridge over the stream."],
                target: "A small group of volunteers is repairing the footbridge over the stream.")
    default: fatalError(kind)
    }
    return p
}

let kinds = "ruled plain invoice python swift javascript terminal two three list chat form mixed rtl tiny faint link email hyphen prose".split(separator: " ").map(String.init)
for kind in kinds {
    if sample == "new" {
        let p = fresh(kind)
        for scale in 1...2 { try autoreleasepool { try p.draw(scale) } }
        continue
    }
    for v in 0..<3 {
        var p = Page(name: "\(kind)-\(v)", size: [15, 18, 21][v], face: ["Helvetica", "AvenirNext-Regular", "Georgia"][v])
        let town = ["Maple", "Foxhill", "Sandy"][v]
        let day = ["Friday", "Tuesday", "Sunday"][v]
        let id = 108 + v * 17
        let mono = ["Menlo", "Courier", "Monaco"][v]
        let indent = v == 1 ? "  " : "    "
        switch kind {
        case "ruled", "plain":
            p.grid = kind == "ruled"
            p.rows([["Town", "Crew", "Route", "Day"], [town, "North", "Loop", day], ["Weston", "Blue", v == 0 ? "" : "Front", "Monday"],
                    ["Harbor", "South", "East", "Saturday"], ["Ocean", "White", "Point", "Thursday"]], [16, 202, 355, 522, 694])
        case "invoice":
            p.rows([["Item", "Qty", "Rate", "Amount"], ["Canvas \(id)", "12", "$12.50", "$150.00"],
                    ["Pine board", "16", "$10.00", "$160.00"], ["Service", "10", "$20.10", "$201.00"],
                    ["Total", "", "", "$511.00"]], [16, 260, 370, 515, 670])
        case "python":
            p.face = mono
            p.lines(["def collect(items):", "\(indent)result = []", "\(indent)for item in items:",
                     "\(indent)\(indent)if item.cost > \(id):", "\(indent)\(indent)\(indent)result.append(item)", "\(indent)return result"])
        case "swift":
            p.face = mono
            p.lines(["func total(_ price: Int) -> Int {", "\(indent)if price >= \(id) {",
                     "\(indent)\(indent)return price * 2", "\(indent)}", "\(indent)return price", "}"])
        case "javascript":
            p.face = mono
            p.dark = true
            p.lines(["function add(x, y) {", "\(indent)const sum = x + y;", "\(indent)return sum / \(id);", "}", "", "console.log(add(4, 8));"])
        case "terminal":
            p.face = mono
            p.dark = true
            p.lines(["$ pwd", "/work/\(town)", "$ git status", "On branch feature-\(id)", "Changes to be committed:", "  modified: notes.md"])
        case "two", "three":
            let chunks = [["The \(town) crew", "reached the river", "early on \(day).", "Nobody got wet."],
                          ["Blue boats left", "the next morning", "before the tide", "turned at noon."],
                          ["Our guide chose", "the shorter trail", "and slept under", "a cedar tree."]]
            for (i, column) in chunks.prefix(kind == "two" ? 2 : 3).enumerated() {
                p.lines(column, 28 + i * (p.size * 12 + 40), 24 + i * v * 3, target: column.joined(separator: " "))
            }
        case "list":
            p.lines(["1. Visit \(town)", "2. Check the schedule", "3. Pack \(id) envelopes", "4. Return on \(day)"])
        case "chat":
            p.lines(["Lee: Are we going to \(town)?", "Sam: Yes, on \(day).", "Lee: What time?", "Sam: Meet at the station at ten."])
        case "form":
            p.rows([["Destination", town], ["Pickup", day], ["Arrival", "Noon"], ["Building", "\(id)"], ["Name", "Cedar Trail"]], [16, 255, 470])
        case "mixed":
            p.lines(["El tren de \(town) llega tarde.", "Un café pour le voyage.", "乗車券を見せてください。", "Please take seat \(id)."])
        case "rtl":
            p.lines(["سوف نسافر صباح الغد", "في القطار رقم \(id)", "إلى المدينة القديمة"], target: "سوف نسافر صباح الغد في القطار رقم \(id) إلى المدينة القديمة")
        case "tiny", "faint", "prose":
            if kind == "tiny" { p.size = 9 + v }
            p.faint = kind == "faint"
            let first = "The last train to \(town) leaves on \(day)"
            let second = "from platform \(id) near the old mill."
            p.lines([first, second, "", "Please keep your ticket", "until the end of the trip."],
                    target: first + " " + second + "\n\nPlease keep your ticket until the end of the trip.")
        case "link":
            let start = "https://example.org/\(town)/"
            let end = "walks/day-\(id)?view=all"
            p.lines([start, end], target: start + end)
        case "email":
            p.lines(["office.\(town)@", "example.org"], target: "office.\(town)@example.org")
        case "hyphen":
            p.lines(["The \(town) office will send infor-", "mation about the well-known", "route by \(day)."],
                    target: "The \(town) office will send information about the well-known route by \(day).")
        default: fatalError(kind)
        }
        for scale in 1...2 { try autoreleasepool { try p.draw(scale) } }
    }
}
