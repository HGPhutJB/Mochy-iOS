import UIKit
import PDFKit
import Compression

extension Notification.Name {
    static let booksChanged = Notification.Name("MochyiOSBooksChanged")
}

enum BookFormat: String, Codable {
    case epub, txt, pdf
    var label: String { return rawValue.uppercased() }
}

struct BookBookmark: Codable, Equatable {
    var chapter: Int
    var fraction: Double
    var label: String
    var date: Date
}

struct BookRecord: Codable, Equatable {
    var id: String
    var title: String
    var author: String
    var format: BookFormat
    var file: String
    var source: String?
    var addedAt: Date
    var chapter: Int = 0
    var fraction: Double = 0
    var chapters: Int = 0
    var bookmarks: [BookBookmark] = []
    var cover: String?          // tên tệp ảnh bìa trong Books/covers (nếu có)
    var temporary: Bool = false // bản đọc tạm từ mạng: chưa lưu vào thư viện, đóng sách là xoá

    /// Tiến độ đọc 0...1 (0 khi chưa biết số chương).
    var progress: Double {
        guard chapters > 0 else { return 0 }
        return min(1, max(0, (Double(chapter) + (format == .pdf ? 0 : fraction)) / Double(chapters)))
    }
}

enum BookError: Error {
    case unsupported, unreadable
    var message: String {
        switch self {
        case .unsupported: return L("Chỉ hỗ trợ EPUB, TXT và PDF")
        case .unreadable: return L("Không đọc được tệp sách này")
        }
    }
}

/// Kho sách: tệp nằm trong Documents/Books, danh sách + tiến độ lưu ở index.json.
final class BookStore: NSObject {
    static let shared = BookStore()
    /// Mọi sách đang có, kể cả bản đọc tạm (chưa lưu).
    private var all: [BookRecord] = []
    /// Sách đã lưu vào thư viện (không gồm bản đọc tạm).
    var books: [BookRecord] { return all.filter { !$0.temporary } }
    private var saveWork: DispatchWorkItem?

    let directory: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Books", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        return dir
    }()
    /// Bản giải nén (EPUB) và trang HTML sinh ra (TXT): có thể xóa bất cứ lúc nào, mở sách sẽ tạo lại.
    let cacheDirectory: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = caches.appendingPathComponent("BookCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        return dir
    }()

    private let coversDirectory: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Books/covers", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        return dir
    }()
    private let coverCache = NSCache<NSString, UIImage>()

    /// Ảnh bìa của sách (nil nếu sách không có bìa: giao diện tự vẽ bìa chữ).
    func coverImage(_ record: BookRecord) -> UIImage? {
        guard let name = record.cover else { return nil }
        if let hit = coverCache.object(forKey: name as NSString) { return hit }
        guard let image = UIImage(contentsOfFile: coversDirectory.appendingPathComponent(name).path) else { return nil }
        coverCache.setObject(image, forKey: name as NSString)
        return image
    }

    private func saveCover(_ data: Data?, ext: String, id: String) -> String? {
        guard let data = data, !data.isEmpty else { return nil }
        let name = id + "." + ext
        do { try data.write(to: coversDirectory.appendingPathComponent(name), options: .atomic) } catch { return nil }
        return name
    }

    private var indexURL: URL { return directory.appendingPathComponent("index.json") }

    private override init() {
        super.init()
        if let data = try? Data(contentsOf: indexURL),
           let list = try? JSONDecoder().decode([BookRecord].self, from: data) {
            all = list
        }
        purgeOrphans()
        NotificationCenter.default.addObserver(self, selector: #selector(saveNow),
                                               name: UIApplication.willResignActiveNotification, object: nil)
    }

    func book(id: String) -> BookRecord? { return all.first { $0.id == id } }
    func fileURL(_ record: BookRecord) -> URL { return directory.appendingPathComponent(record.file) }

    @objc func saveNow() {
        saveWork?.cancel()
        saveWork = nil
        if let data = try? JSONEncoder().encode(books) { try? data.write(to: indexURL, options: .atomic) }
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }

    private func changed() {
        saveNow()
        NotificationCenter.default.post(name: .booksChanged, object: nil)
    }

    // MARK: - Thêm / xóa

    /// Sao chép một tệp sách vào kho. `source` là nguồn gốc (ví dụ tên kho sách công cộng) để hiển thị cho người dùng.
    @discardableResult
    func add(from url: URL, title: String? = nil, author: String? = nil, source: String? = nil, temporary: Bool = false) throws -> BookRecord {
        let ext = url.pathExtension.lowercased()
        guard let format = BookFormat(rawValue: ext) else { throw BookError.unsupported }
        let id = UUID().uuidString
        let name = id + "." + ext
        let dest = directory.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: dest)
        do { try FileManager.default.copyItem(at: url, to: dest) } catch { throw BookError.unreadable }

        var record = BookRecord(id: id, title: title ?? url.deletingPathExtension().lastPathComponent,
                                author: author ?? "", format: format, file: name, source: source, addedAt: Date())
        record.temporary = temporary
        switch format {
        case .epub:
            guard let epub = EPUBLoader.metadata(of: dest) else {
                try? FileManager.default.removeItem(at: dest)
                throw BookError.unreadable
            }
            if title == nil, !epub.title.isEmpty { record.title = epub.title }
            if author == nil { record.author = epub.author }
            record.chapters = epub.chapters
            record.cover = saveCover(epub.cover, ext: epub.coverExt, id: id)
        case .pdf:
            guard let doc = PDFDocument(url: dest) else {
                try? FileManager.default.removeItem(at: dest)
                throw BookError.unreadable
            }
            if title == nil, let t = doc.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String, !t.isEmpty { record.title = t }
            if author == nil, let a = doc.documentAttributes?[PDFDocumentAttribute.authorAttribute] as? String { record.author = a }
            record.chapters = doc.pageCount
            let thumb = doc.page(at: 0)?.thumbnail(of: CGSize(width: 300, height: 420), for: .mediaBox)
            record.cover = saveCover(thumb?.jpegData(compressionQuality: 0.8), ext: "jpg", id: id)
        case .txt:
            break
        }
        all.insert(record, at: 0)
        if !temporary { changed() }
        return record
    }

    /// Giữ bản đọc tạm lại thành sách trong thư viện.
    func keep(id: String) {
        guard let i = all.firstIndex(where: { $0.id == id }), all[i].temporary else { return }
        all[i].temporary = false
        changed()
    }

    /// Bỏ bản đọc tạm chưa được lưu (gọi khi đóng sách); sách đã lưu thì không bị đụng tới.
    func discardTemporary(id: String) {
        guard let rec = all.first(where: { $0.id == id }), rec.temporary else { return }
        saveWork?.cancel()
        try? FileManager.default.removeItem(at: fileURL(rec))
        try? FileManager.default.removeItem(at: cacheDirectory.appendingPathComponent(rec.id))
        if let c = rec.cover { try? FileManager.default.removeItem(at: coversDirectory.appendingPathComponent(c)) }
        all.removeAll { $0.id == id }
    }

    /// Dọn tệp mồ côi (bản đọc tạm còn sót khi app bị tắt giữa chừng).
    private func purgeOrphans() {
        let known = Set(all.map { $0.file })
        let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        for f in files where ["epub", "txt", "pdf"].contains((f as NSString).pathExtension.lowercased()) && !known.contains(f) {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(f))
            try? FileManager.default.removeItem(at: cacheDirectory.appendingPathComponent((f as NSString).deletingPathExtension))
        }
    }

    func remove(_ record: BookRecord) {
        try? FileManager.default.removeItem(at: fileURL(record))
        try? FileManager.default.removeItem(at: cacheDirectory.appendingPathComponent(record.id))
        if let c = record.cover { try? FileManager.default.removeItem(at: coversDirectory.appendingPathComponent(c)) }
        all.removeAll { $0.id == record.id }
        changed()
    }

    // MARK: - Tiến độ, đánh dấu

    func setProgress(id: String, chapter: Int, fraction: Double) {
        guard let i = all.firstIndex(where: { $0.id == id }) else { return }
        all[i].chapter = chapter
        all[i].fraction = min(1, max(0, fraction))
        scheduleSave()
    }

    func setChapters(id: String, count: Int) {
        guard let i = all.firstIndex(where: { $0.id == id }), all[i].chapters != count else { return }
        all[i].chapters = count
        scheduleSave()
    }

    func addBookmark(id: String, _ mark: BookBookmark) {
        guard let i = all.firstIndex(where: { $0.id == id }) else { return }
        all[i].bookmarks.append(mark)
        saveNow()
    }

    func removeBookmark(id: String, at index: Int) {
        guard let i = all.firstIndex(where: { $0.id == id }), index >= 0, index < all[i].bookmarks.count else { return }
        all[i].bookmarks.remove(at: index)
        saveNow()
    }

    func touch(id: String) {
        // Sách vừa mở đưa lên đầu danh sách.
        guard let i = all.firstIndex(where: { $0.id == id }), i > 0 else { return }
        let b = all.remove(at: i)
        all.insert(b, at: 0)
        saveNow()
        NotificationCenter.default.post(name: .booksChanged, object: nil)
    }
}

// MARK: - Đọc tệp zip (EPUB)

/// Bộ đọc zip tối giản: chỉ cần đọc tệp EPUB (stored + deflate, không zip64).
final class MiniZip {
    struct Entry { let name: String; let method: Int; let compSize: Int; let size: Int; let offset: Int }
    private let data: Data
    private(set) var entries: [String: Entry] = [:]
    private(set) var order: [String] = []

    init?(url: URL) {
        guard let d = try? Data(contentsOf: url, options: .mappedIfSafe), d.count > 22 else { return nil }
        data = d
        guard parse() else { return nil }
    }

    private func u16(_ o: Int) -> Int { return Int(data[o]) | Int(data[o + 1]) << 8 }
    private func u32(_ o: Int) -> Int { return u16(o) | u16(o + 2) << 16 }

    private func parse() -> Bool {
        var eocd = -1
        var i = data.count - 22
        let lowest = max(0, data.count - 22 - 65535)
        while i >= lowest {
            if u32(i) == 0x06054b50 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { return false }
        let count = u16(eocd + 10)
        var p = u32(eocd + 16)
        for _ in 0..<count {
            guard p + 46 <= data.count, u32(p) == 0x02014b50 else { break }
            let method = u16(p + 10)
            let compSize = u32(p + 20)
            let size = u32(p + 24)
            let nameLen = u16(p + 28), extraLen = u16(p + 30), commentLen = u16(p + 32)
            let offset = u32(p + 42)
            guard p + 46 + nameLen <= data.count else { break }
            let nameData = data.subdata(in: (p + 46)..<(p + 46 + nameLen))
            if let name = String(data: nameData, encoding: .utf8) {
                entries[name] = Entry(name: name, method: method, compSize: compSize, size: size, offset: offset)
                order.append(name)
            }
            p += 46 + nameLen + extraLen + commentLen
        }
        return !entries.isEmpty
    }

    func read(_ name: String) -> Data? {
        guard let e = entries[name] else { return nil }
        let o = e.offset
        guard o + 30 <= data.count, u32(o) == 0x04034b50 else { return nil }
        let start = o + 30 + u16(o + 26) + u16(o + 28)
        guard start + e.compSize <= data.count else { return nil }
        let comp = data.subdata(in: start..<(start + e.compSize))
        if e.method == 0 { return comp }
        guard e.method == 8 else { return nil }
        if e.size == 0 { return Data() }
        var out = Data(count: e.size)
        let written: Int = out.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) -> Int in
            comp.withUnsafeBytes { (src: UnsafeRawBufferPointer) -> Int in
                guard let d = dst.bindMemory(to: UInt8.self).baseAddress,
                      let s = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(d, e.size, s, e.compSize, nil, COMPRESSION_ZLIB)
            }
        }
        return written == e.size ? out : nil
    }

    /// Giải nén hết vào `dir`; bỏ qua tên đường dẫn thoát ra ngoài thư mục đích.
    func extractAll(to dir: URL) -> Bool {
        let fm = FileManager.default
        for name in order {
            if name.hasSuffix("/") { continue }
            let parts = name.split(separator: "/").map(String.init)
            if name.hasPrefix("/") || parts.contains("..") { continue }
            guard let bytes = read(name) else { return false }
            let target = dir.appendingPathComponent(name)
            try? fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: nil)
            do { try bytes.write(to: target) } catch { return false }
        }
        return true
    }
}

// MARK: - Mô hình sách đọc được (EPUB, TXT)

struct TOCItem {
    var title: String
    var chapter: Int
    var anchor: String?
}

struct WebBook {
    var title: String
    var root: URL
    var spine: [URL]
    var toc: [TOCItem]
}

enum HTMLText {
    static func decode(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (k, v) in [("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&nbsp;", " ")] {
            t = t.replacingOccurrences(of: k, with: v)
        }
        return t.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func escape(_ s: String) -> String {
        return s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    /// Các khớp của biểu thức chính quy, mỗi khớp là mảng nhóm bắt (nhóm không khớp là "").
    static func matches(_ pattern: String, in text: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length)).map { m in
            (1..<max(1, m.numberOfRanges)).map { i in
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
        }
    }

    /// Thuộc tính của một thẻ: ` a="x" b='y'` thành [a: x, b: y].
    static func attributes(_ s: String) -> [String: String] {
        var out: [String: String] = [:]
        for m in matches("([\\w:\\-]+)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')", in: s) {
            out[m[0].lowercased()] = m[1].isEmpty ? m[2] : m[1]
        }
        return out
    }
}

enum EPUBLoader {
    struct Package {
        var title = ""
        var author = ""
        var opfPath = ""
        var spine: [String] = []          // đường dẫn trong zip, đã giải mã %xx
        var tocPath: String?              // nav.xhtml hoặc toc.ncx (đường dẫn trong zip)
        var tocIsNav = false
        var coverPath: String?
    }

    private static func resolve(_ href: String, base: String) -> String {
        let clean = (href.components(separatedBy: "#").first ?? href)
        let decoded = clean.removingPercentEncoding ?? clean
        let dir = (base as NSString).deletingLastPathComponent
        var parts: [String] = dir.isEmpty ? [] : dir.split(separator: "/").map(String.init)
        for seg in decoded.split(separator: "/").map(String.init) {
            if seg == "." || seg.isEmpty { continue }
            if seg == ".." { if !parts.isEmpty { parts.removeLast() } } else { parts.append(seg) }
        }
        return parts.joined(separator: "/")
    }

    static func package(in zip: MiniZip) -> Package? {
        guard let cdata = zip.read("META-INF/container.xml"), let container = String(data: cdata, encoding: .utf8),
              let rootfile = HTMLText.matches("<rootfile\\b([^>]*)>", in: container).first,
              let full = HTMLText.attributes(rootfile[0])["full-path"],
              let odata = zip.read(full), let opf = String(data: odata, encoding: .utf8) else { return nil }
        var pkg = Package()
        pkg.opfPath = full
        pkg.title = HTMLText.matches("<dc:title[^>]*>(.*?)</dc:title>", in: opf).first.map { HTMLText.decode($0[0]) } ?? ""
        pkg.author = HTMLText.matches("<dc:creator[^>]*>(.*?)</dc:creator>", in: opf).first.map { HTMLText.decode($0[0]) } ?? ""

        var items: [String: [String: String]] = [:]
        for m in HTMLText.matches("<item\\b([^>]*)>", in: opf) {
            let a = HTMLText.attributes(m[0])
            if let id = a["id"] { items[id] = a }
        }
        // Ảnh bìa: thuộc tính cover-image (EPUB 3), thẻ <meta name="cover"> (EPUB 2), hoặc ảnh có "cover" trong tên.
        if let item = items.values.first(where: { ($0["properties"] ?? "").contains("cover-image") }), let href = item["href"] {
            pkg.coverPath = resolve(href, base: full)
        } else if let meta = HTMLText.matches("<meta\\b([^>]*)>", in: opf).map({ HTMLText.attributes($0[0]) }).first(where: { $0["name"] == "cover" }),
                  let id = meta["content"], let href = items[id]?["href"] {
            pkg.coverPath = resolve(href, base: full)
        } else if let item = items.values.first(where: {
            ($0["media-type"] ?? "").hasPrefix("image/") && (($0["id"] ?? "") + ($0["href"] ?? "")).lowercased().contains("cover")
        }), let href = item["href"] {
            pkg.coverPath = resolve(href, base: full)
        }
        for m in HTMLText.matches("<itemref\\b([^>]*)>", in: opf) {
            let a = HTMLText.attributes(m[0])
            if let idref = a["idref"], let href = items[idref]?["href"] { pkg.spine.append(resolve(href, base: full)) }
        }
        if let nav = items.values.first(where: { ($0["properties"] ?? "").contains("nav") }), let href = nav["href"] {
            pkg.tocPath = resolve(href, base: full)
            pkg.tocIsNav = true
        } else if let spineTag = HTMLText.matches("<spine\\b([^>]*)>", in: opf).first,
                  let tocId = HTMLText.attributes(spineTag[0])["toc"], let href = items[tocId]?["href"] {
            pkg.tocPath = resolve(href, base: full)
        } else if let ncx = items.values.first(where: { ($0["media-type"] ?? "") == "application/x-dtbncx+xml" }), let href = ncx["href"] {
            pkg.tocPath = resolve(href, base: full)
        }
        return pkg.spine.isEmpty ? nil : pkg
    }

    /// Chỉ đọc tiêu đề/tác giả/số chương, không giải nén.
    static func metadata(of url: URL) -> (title: String, author: String, chapters: Int, cover: Data?, coverExt: String)? {
        guard let zip = MiniZip(url: url), let pkg = package(in: zip) else { return nil }
        let cover = pkg.coverPath.flatMap { zip.read($0) }
        let ext = ((pkg.coverPath ?? "") as NSString).pathExtension.lowercased()
        return (pkg.title, pkg.author, pkg.spine.count, cover, ext.isEmpty ? "jpg" : ext)
    }

    static func load(record: BookRecord, store: BookStore) -> WebBook? {
        let src = store.fileURL(record)
        let root = store.cacheDirectory.appendingPathComponent(record.id, isDirectory: true)
        let marker = root.appendingPathComponent(".done")
        guard let zip = MiniZip(url: src), let pkg = package(in: zip) else { return nil }
        if !FileManager.default.fileExists(atPath: marker.path) {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: nil)
            guard zip.extractAll(to: root) else { return nil }
            FileManager.default.createFile(atPath: marker.path, contents: Data(), attributes: nil)
        }
        let spine = pkg.spine.map { root.appendingPathComponent($0) }
        var toc: [TOCItem] = []
        if let tocPath = pkg.tocPath, let data = zip.read(tocPath), let text = String(data: data, encoding: .utf8) {
            var pairs: [(String, String)] = []   // (tiêu đề, href)
            if pkg.tocIsNav {
                let navBody = HTMLText.matches("<nav\\b[^>]*toc[^>]*>(.*?)</nav>", in: text).first?[0] ?? text
                for m in HTMLText.matches("<a\\b([^>]*)>(.*?)</a>", in: navBody) {
                    if let href = HTMLText.attributes(m[0])["href"] { pairs.append((HTMLText.decode(m[1]), href)) }
                }
            } else {
                for m in HTMLText.matches("<navLabel>\\s*<text>(.*?)</text>\\s*</navLabel>\\s*<content\\b([^>]*)>", in: text) {
                    if let src = HTMLText.attributes(m[1])["src"] { pairs.append((HTMLText.decode(m[0]), src)) }
                }
            }
            for (title, href) in pairs where !title.isEmpty {
                let path = resolve(href, base: tocPath)
                guard let idx = pkg.spine.firstIndex(of: path) else { continue }
                let frag = href.components(separatedBy: "#").dropFirst().first
                toc.append(TOCItem(title: title, chapter: idx, anchor: frag.flatMap { $0.isEmpty ? nil : ($0.removingPercentEncoding ?? $0) }))
            }
        }
        if toc.isEmpty {
            toc = spine.indices.map { TOCItem(title: Lf("Phần %@", $0 + 1), chapter: $0, anchor: nil) }
        }
        return WebBook(title: record.title, root: root, spine: spine, toc: toc)
    }
}

// MARK: - TXT thành các trang HTML

enum TextLoader {
    static func decode(_ data: Data) -> String? {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) { return String(data: data, encoding: .utf16) }
        if let s = String(data: data, encoding: .utf8) { return s }
        return String(data: data, encoding: .windowsCP1252) ?? String(data: data, encoding: .isoLatin1)
    }

    static func load(record: BookRecord, store: BookStore) -> WebBook? {
        let root = store.cacheDirectory.appendingPathComponent(record.id, isDirectory: true)
        let marker = root.appendingPathComponent(".done")
        var count = 0
        if FileManager.default.fileExists(atPath: marker.path),
           let s = try? String(contentsOf: marker, encoding: .utf8), let n = Int(s), n > 0 {
            count = n
        } else {
            guard let data = try? Data(contentsOf: store.fileURL(record)), var text = decode(data) else { return nil }
            text = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: nil)
            let paragraphs = text.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            // Tệp ngắt dòng cứng (~70 ký tự mỗi dòng, kiểu Gutenberg): nối dòng thành đoạn; còn lại giữ xuống dòng.
            let lines = text.components(separatedBy: "\n").filter { !$0.isEmpty }.map { $0.count }
            let hardWrapped = !lines.isEmpty && Double(lines.filter { $0 >= 40 && $0 <= 90 }.count) / Double(lines.count) > 0.6
            var chunks: [String] = []
            var current = ""
            var size = 0
            for p in paragraphs {
                let esc = HTMLText.escape(p)
                current += "<p>" + (hardWrapped ? esc.replacingOccurrences(of: "\n", with: " ") : esc.replacingOccurrences(of: "\n", with: "<br>")) + "</p>\n"
                size += p.count
                if size >= 12000 { chunks.append(current); current = ""; size = 0 }
            }
            if !current.isEmpty || chunks.isEmpty { chunks.append(current) }
            for (i, body) in chunks.enumerated() {
                let html = "<!DOCTYPE html><html><head><meta charset=\"utf-8\"></head><body>\n" + body + "</body></html>"
                guard (try? html.write(to: root.appendingPathComponent("c\(i).html"), atomically: true, encoding: .utf8)) != nil else { return nil }
            }
            count = chunks.count
            try? String(count).write(to: marker, atomically: true, encoding: .utf8)
        }
        let spine = (0..<count).map { root.appendingPathComponent("c\($0).html") }
        let toc = (0..<count).map { TOCItem(title: Lf("Phần %@", $0 + 1), chapter: $0, anchor: nil) }
        return WebBook(title: record.title, root: root, spine: spine, toc: toc)
    }
}
