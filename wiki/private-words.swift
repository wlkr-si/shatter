import AppKit

func stop(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

guard CommandLine.arguments.count == 2 else { stop("Choose a new .noindex folder.") }
let dir = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
guard dir.lastPathComponent.hasSuffix(".noindex") else { stop("Choose a new .noindex folder.") }

let kinds = ["email", "phone", "card", "iban", "ssn", "id", "address", "ip", "mac", "key", "token", "password", "pem", "cookie", "url"]
let controls = ["version", "date", "order", "hash", "price"]
let sizes = [11,12,13,14,16,17,18,20,22,24,11,13,14,15,18,20,9,10,11,14,12,15,17,13,16,11,12,14,18,12]

func sample(_ kind: String, _ i: Int) -> (String, String) {
    var seed = UInt64(i + 1) * 931
    func letters(_ n: Int, _ alphabet: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz") -> String {
        let chars = Array(alphabet)
        return String((0..<n).map { _ in
            seed = seed &* 6364136223846793005 &+ 1
            return chars[Int(seed >> 32) % chars.count]
        })
    }
    let suffix = String(10 + i)
    switch kind {
    case "email": return ("Recipient", "ivy+paper\(i)@example.test")
    case "phone": return ("Call", ["+1 (202) 555-01", "+44 20 7946 00", "+61 2 5550 12", "+33 1 99 00 12 ", "(202) 555-01"][i % 5] + suffix)
    case "card":
        let body = "4900 0000 0000 0" + suffix
        var sum = 0
        for (j, d) in body.compactMap(\.wholeNumberValue).enumerated() {
            let n = j % 2 == 0 ? d * 2 : d
            sum += n > 9 ? n - 9 : n
        }
        return ("Card", body + String((10 - sum % 10) % 10))
    case "iban":
        let body = "0000 0000 1234 5678 " + suffix
        let rem = (body + "131400").compactMap(\.wholeNumberValue).reduce(0) { ($0 * 10 + $1) % 97 }
        return ("IBAN", "DE" + String(format:"%02d", 98 - rem) + " " + body)
    case "ssn": return ("SSN", "000-62-31" + suffix)
    case "id": return i % 2 == 0 ? ("NI number", "QQ 12 34 \(suffix) A") : ("Passport", "X00001\(suffix)9")
    case "address": return ("Ship to", "\(i + 10) Blue Finch " + ["Lane", "Road", "Street", "Ave.", "Blvd"][i % 5])
    case "ip": return ("Host", i % 2 == 0 ? "192.0.2.\(suffix)" : "2001:db8::a\(suffix)")
    case "mac": return ("Device", "02:5A:C3:4B:90:" + suffix)
    case "key": return ("Value", ["ghp_" + letters(36), "sk_live_" + letters(24), "AKIA" + letters(16,"ABCDEFGHIJKLMNOPQRSTUVWXYZ"), "AIza" + letters(35), "glpat-" + letters(20)][i % 5])
    case "token": return ("Authorization", "Bearer " + letters(28))
    case "password": return (["Password", "Passphrase", "pwd"][i % 3], letters(10) + "!" + suffix)
    case "pem": return ("", "-----BEGIN PRIVATE KEY-----\n" + letters(36) + "\n" + letters(30) + "==\n-----END PRIVATE KEY-----")
    case "cookie": return ("Cookie", "sid=" + letters(16) + "; user=" + letters(8))
    case "url": return ("Open", "https://example.test/invite?token=" + letters(18))
    case "version": return ("Version", i % 2 == 0 ? "1.20.04.\(suffix)" : "2026.12.\(suffix)")
    case "date": return ("Date", i % 2 == 0 ? "2026-12-\(suffix)" : "\(suffix)-02-2026")
    case "order": return ("Order", "\(7301829040 + i)")
    case "hash": return ("Commit", letters(40, "abcdef0123456789"))
    default: return ("Price", "$1,23\(i).75")
    }
}

func command(_ args: [String]) throws -> [String:Any] {
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "tools/dev")
    process.arguments = args + ["--json"]
    process.standardOutput = pipe
    process.standardError = FileHandle.standardError
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard let result = try JSONSerialization.jsonObject(with: data) as? [String:Any] else { stop("Expected a JSON reply.") }
    if let error = result["error"], result["code"] as? String != "not-found" { stop("\(error)") }
    return result
}

func measure(_ kind: String, _ i: Int) throws {
    let (label, value) = sample(kind, i)
    let positive = kinds.contains(kind)
    let scale = (16...19).contains(i) ? 1 : 2
    let size = CGFloat(sizes[i] * scale)
    let mono = [3,4,9,10,15,19,21,24,26].contains(i)
    let dark = i % 4 == 3 || i % 4 == 0
    let font = mono ? NSFont.monospacedSystemFont(ofSize:size, weight:.regular) : NSFont(name: ["Helvetica Neue","Georgia","Arial"][i % 3], size:size)!
    let ink = (20...21).contains(i) ? 0.54 : dark ? 0.96 : 0.12
    let style: [NSAttributedString.Key:Any] = [.font:font, .foregroundColor:NSColor(white:ink,alpha:1), .kern:(26...27).contains(i) ? size * 0.22 : 0]
    func width(_ s: String) -> CGFloat { (s as NSString).size(withAttributes: style).width.rounded(.up) }
    let prefix = label.isEmpty ? "" : mono && i % 2 == 0 ? "let \(label.lowercased()) =" : mono ? "$ \(label):" : "\(label):"
    let start = size + width(prefix) + (i % 5 == 1 ? size * 4 : size * 0.55)
    var lines = value.components(separatedBy:"\n")
    if (22...25).contains(i) && lines.count == 1 {
        let cut = value.count / 2 + i % 2
        lines = [String(value.prefix(cut)), String(value.dropFirst(cut))]
    }
    let w = Int(start + lines.map(width).max()! + size * 4)
    let h = Int(size * (5 + CGFloat(lines.count) * 1.45))
    let turned = i == 29
    let W = turned ? h : w, H = turned ? w : h
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:W,pixelsHigh:H,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:W * 4,bitsPerPixel:32)!
    let context = NSGraphicsContext(bitmapImageRep:bitmap)!.cgContext
    NSGraphicsContext.saveGraphicsState()
    context.translateBy(x:0,y:CGFloat(H))
    context.scaleBy(x:1,y:-1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext:context,flipped:true)
    NSColor(white:dark ? 0.10 : 0.97,alpha:1).setFill()
    context.fill(CGRect(x:0,y:0,width:W,height:H))
    if turned {
        context.translateBy(x:CGFloat(W), y:0)
        context.rotate(by:.pi/2)
    } else if i == 28 {
        context.translateBy(x:size, y:0)
        context.rotate(by:0.035)
    }
    let ptr = bitmap.bitmapData!
    let background = ptr[0]
    for (j, line) in lines.enumerated() {
        (line as NSString).draw(at:NSPoint(x:start,y:size * (2.8 + CGFloat(j) * 1.45)),withAttributes:style)
    }
    var target = [Int]()
    for p in 0..<(W*H) where ptr[4*p] != background { target.append(p) }
    (prefix as NSString).draw(at:NSPoint(x:size,y:size * 2.8),withAttributes:style)
    let title = i % 5 == 1 ? "Field         Value" : mono ? "session.log" : "Details"
    (title as NSString).draw(at:NSPoint(x:size,y:size * 0.55),withAttributes:style)
    NSGraphicsContext.restoreGraphicsState()
    let name = "\(kind)-\(i)"
    let file = dir.appendingPathComponent(name + ".png"), folder = dir.appendingPathComponent(name)
    try bitmap.representation(using:.png,properties:[:])!.write(to:file,options:.withoutOverwriting)
    let reply = try command(["prepare","batch",file.path,"--redact","private","--folder",folder.path])
    var covered = 0, other = 0
    if reply["error"] == nil {
        let png = try Data(contentsOf:folder.appendingPathComponent("1.png"))
        let image = NSBitmapImageRep(data:png)!.cgImage!
        let out = CGContext(data:nil,width:W,height:H,bitsPerComponent:8,bytesPerRow:W*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        out.draw(image,in:CGRect(x:0,y:0,width:W,height:H))
        let pixels = out.data!.assumingMemoryBound(to:UInt8.self)
        for p in target where pixels[4*p] == 0 { covered += 1 }
        for p in 0..<(W*H) where ptr[4*p] != background && pixels[4*p] == 0 { other += 1 }
        other -= covered
    }
    let found = covered > 0
    let full = found && covered == target.count
    let typed = (reply["counts"] as? [String:Int] ?? [:]).filter { $0.value > 0 }.keys.sorted().joined(separator:",")
    let wrong = positive ? other > 0 : found || other > 0
    print("\(name)\t\(i < 16 ? "ordinary" : "stress")\t\(found ? 1 : 0)\t\(full ? 1 : 0)\t\(wrong ? 1 : 0)\t\(covered)/\(target.count)\t\(typed)\t\(reply["warning"] ?? "")")
    fflush(stdout)
}

do {
    let status = try command(["status"])
    guard status["dev"] as? Bool == true, status["running"] as? Bool == true else { stop("Use a running development resident.") }
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    for kind in kinds + controls {
        for i in 0..<(kinds.contains(kind) ? sizes.count : 20) {
            try autoreleasepool { try measure(kind,i) }
        }
    }
} catch {
    stop(error.localizedDescription)
}
