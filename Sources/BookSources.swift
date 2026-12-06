import UIKit

/// Một cuốn sách tìm được trên mạng (chỉ nguồn công khai, tải về dạng EPUB).
struct OnlineBook: Codable {
    let title: String
    let author: String
    let source: String      // tên nguồn hiển thị
    let note: String        // giấy phép / ghi chú hiển thị khi xác nhận tải
    let language: String
    let url: URL
    var cover: URL? = nil   // ảnh bìa (nếu nguồn có)
}

/// Tìm và tải sách từ: kho sách công cộng Project Gutenberg (qua Gutendex, dự phòng OPDS chính thức) và Wikisource tiếng Việt.
enum BookSources {
    static let gutenbergName = "Project Gutenberg"
    static let wikisourceName = "Wikisource (vi)"
    private static let userAgent = "MochyRemake/1.0 (https://github.com/HGPhutJB/Mochy-iOS)"

    private static func request(_ url: URL, timeout: TimeInterval = 20) -> URLRequest {
        var r = URLRequest(url: url)
        r.timeoutInterval = timeout
        r.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        return r
    }

    /// Gọi `completion` trên main: danh sách gộp các nguồn + tên các nguồn bị lỗi mạng/định dạng.
    static func search(_ query: String, completion: @escaping ([OnlineBook], [String]) -> Void) {
        let group = DispatchGroup()
        var gutenberg: [OnlineBook] = []
        var wiki: [OnlineBook] = []
        var failures: [String] = []
        group.enter()
        searchGutenberg(query) { list, failed in
            gutenberg = list
            if failed { failures.append(gutenbergName) }
            group.leave()
        }
        group.enter()
        searchWikisource(query) { list, failed in
            wiki = list
            if failed { failures.append(wikisourceName) }
            group.leave()
        }
        group.notify(queue: .main) { completion(gutenberg + wiki, failures) }
    }

    // MARK: - Project Gutenberg

    private static func flipName(_ name: String) -> String {
        let parts = name.components(separatedBy: ", ")
        return parts.count == 2 ? parts[1] + " " + parts[0] : name
    }

    private static func gutenbergBook(id: String, title: String, author: String, language: String, link: String?, cover: String? = nil) -> OnlineBook? {
        guard let url = URL(string: link ?? "https://www.gutenberg.org/ebooks/\(id).epub3.images") else { return nil }
        return OnlineBook(title: title, author: author, source: gutenbergName,
                          note: L("Sách thuộc phạm vi công cộng tại Hoa Kỳ."), language: language, url: url,
                          cover: URL(string: cover ?? "https://www.gutenberg.org/cache/epub/\(id)/pg\(id).cover.medium.jpg"))
    }

    /// Đọc JSON của Gutendex; nil nếu không phải JSON hợp lệ.
    private static func parseGutendex(_ data: Data?, limit: Int) -> [OnlineBook]? {
        guard let data = data,
              let obj = (try? JSONSerialization.jsonObject(with: data, options: [])) as? [String: Any],
              let results = obj["results"] as? [[String: Any]] else { return nil }
        var out: [OnlineBook] = []
        for b in results {
            guard let id = b["id"] as? Int, let title = b["title"] as? String, (b["copyright"] as? Bool) != true else { continue }
            let authors = (b["authors"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }.map(flipName)
            let formats = b["formats"] as? [String: String] ?? [:]
            let lang = (b["languages"] as? [String])?.first ?? ""
            if let book = gutenbergBook(id: String(id), title: title, author: authors.joined(separator: ", "),
                                        language: lang, link: formats["application/epub+zip"], cover: formats["image/jpeg"]) { out.append(book) }
            if out.count >= limit { break }
        }
        return out
    }

    /// Đọc nguồn OPDS (XML) của Project Gutenberg; nil nếu không phải feed.
    private static func parseOPDS(_ data: Data?, limit: Int) -> [OnlineBook]? {
        guard let data = data, let xml = String(data: data, encoding: .utf8), xml.contains("<feed") else { return nil }
        var out: [OnlineBook] = []
        for m in HTMLText.matches("<entry>(.*?)</entry>", in: xml) {
            guard let idMatch = HTMLText.matches("/ebooks/(\\d+)\\.opds", in: m[0]).first,
                  let title = HTMLText.matches("<title>(.*?)</title>", in: m[0]).first.map({ HTMLText.decode($0[0]) }),
                  !title.isEmpty else { continue }
            let author = HTMLText.matches("<content[^>]*>(.*?)</content>", in: m[0]).first.map { HTMLText.decode($0[0]) } ?? ""
            if let book = gutenbergBook(id: idMatch[0], title: title, author: author, language: "", link: nil) { out.append(book) }
            if out.count >= limit { break }
        }
        return out
    }

    /// Gutendex trước; lỗi hoặc rỗng thì hỏi nguồn OPDS chính thức. `done` trên main, `true` = cả hai đều lỗi.
    private static func fetchGutenberg(gutendex: URL?, opds: URL?, limit: Int, done: @escaping ([OnlineBook], Bool) -> Void) {
        func viaOPDS() {
            guard let opds = opds else { DispatchQueue.main.async { done([], true) }; return }
            URLSession.shared.dataTask(with: request(opds)) { data, _, _ in
                let list = parseOPDS(data, limit: limit)
                DispatchQueue.main.async { done(list ?? [], list == nil) }
            }.resume()
        }
        guard let gutendex = gutendex else { viaOPDS(); return }
        URLSession.shared.dataTask(with: request(gutendex)) { data, _, _ in
            if let list = parseGutendex(data, limit: limit), !list.isEmpty {
                DispatchQueue.main.async { done(list, false) }
            } else {
                viaOPDS()
            }
        }.resume()
    }

    private static func searchGutenberg(_ query: String, done: @escaping ([OnlineBook], Bool) -> Void) {
        var g = URLComponents(string: "https://gutendex.com/books")!
        g.queryItems = [URLQueryItem(name: "search", value: query)]
        var o = URLComponents(string: "https://www.gutenberg.org/ebooks/search.opds/")!
        o.queryItems = [URLQueryItem(name: "query", value: query)]
        fetchGutenberg(gutendex: g.url, opds: o.url, limit: 15, done: done)
    }

    // MARK: - Đề xuất hôm nay

    private static let recDayKey = "books.rec.day2"
    private static let recDataKey = "books.rec.data2"

    /// Sách nổi tiếng của Project Gutenberg, đổi trang theo ngày; lưu cả ngày để khỏi tải lại. `completion` trên main.
    static func recommended(completion: @escaping ([OnlineBook]) -> Void) {
        let d = UserDefaults.standard
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        if d.integer(forKey: recDayKey) == day, let data = d.data(forKey: recDataKey),
           let cached = try? JSONDecoder().decode([OnlineBook].self, from: data), !cached.isEmpty {
            completion(cached)
            return
        }
        var g = URLComponents(string: "https://gutendex.com/books")!
        g.queryItems = [URLQueryItem(name: "page", value: String(day % 6 + 1))]
        var o = URLComponents(string: "https://www.gutenberg.org/ebooks/search.opds/")!
        o.queryItems = [URLQueryItem(name: "sort_order", value: "downloads")]
        fetchGutenberg(gutendex: g.url, opds: o.url, limit: 12) { list, _ in
            if !list.isEmpty, let data = try? JSONEncoder().encode(list) {
                d.set(day, forKey: recDayKey)
                d.set(data, forKey: recDataKey)
            }
            completion(list)
        }
    }

    // MARK: - Wikisource tiếng Việt

    private static func wikisourceBook(_ title: String) -> OnlineBook? {
        var e = URLComponents(string: "https://ws-export.wmcloud.org/")!
        e.queryItems = [URLQueryItem(name: "format", value: "epub"), URLQueryItem(name: "lang", value: "vi"),
                        URLQueryItem(name: "page", value: title)]
        guard let link = e.url else { return nil }
        return OnlineBook(title: title, author: "", source: wikisourceName,
                          note: L("Văn bản trên Wikisource (phạm vi công cộng hoặc giấy phép mở), xuất EPUB bằng công cụ của Wikimedia."),
                          language: "vi", url: link)
    }

    /// Trang gốc của tác phẩm (không có "/") lên trước: xuất EPUB trang gốc sẽ gồm cả các chương con.
    private static func wikisourceBooks(titles: [String], limit: Int) -> [OnlineBook] {
        let sorted = titles.filter { !$0.contains("/") } + titles.filter { $0.contains("/") }
        return sorted.prefix(limit).compactMap(wikisourceBook)
    }

    private static func wikisourceAPI(_ items: [URLQueryItem], parse: @escaping ([String: Any]) -> [String]?, done: @escaping ([String]?) -> Void) {
        var c = URLComponents(string: "https://vi.wikisource.org/w/api.php")!
        c.queryItems = items + [URLQueryItem(name: "format", value: "json")]
        guard let url = c.url else { DispatchQueue.main.async { done(nil) }; return }
        URLSession.shared.dataTask(with: request(url)) { data, _, _ in
            var titles: [String]?
            if let data = data, let obj = (try? JSONSerialization.jsonObject(with: data, options: [])) as? [String: Any] { titles = parse(obj) }
            DispatchQueue.main.async { done(titles) }
        }.resume()
    }

    private static func searchWikisource(_ query: String, done: @escaping ([OnlineBook], Bool) -> Void) {
        wikisourceAPI([URLQueryItem(name: "action", value: "query"), URLQueryItem(name: "list", value: "search"),
                       URLQueryItem(name: "srsearch", value: query), URLQueryItem(name: "srnamespace", value: "0"),
                       URLQueryItem(name: "srlimit", value: "20")],
                      parse: { obj in
                          guard let q = obj["query"] as? [String: Any], let hits = q["search"] as? [[String: Any]] else { return nil }
                          return hits.compactMap { $0["title"] as? String }
                      }) { titles in
            done(titles.map { wikisourceBooks(titles: $0, limit: 12) } ?? [], titles == nil)
        }
    }

    /// Các tác phẩm trong một thể loại của Wikisource; thể loại trống/không có thì tìm theo từ khóa.
    private static func wikisourceCategory(_ name: String, limit: Int, done: @escaping ([OnlineBook]) -> Void) {
        wikisourceAPI([URLQueryItem(name: "action", value: "query"), URLQueryItem(name: "list", value: "categorymembers"),
                       URLQueryItem(name: "cmtitle", value: "Thể loại:" + name), URLQueryItem(name: "cmtype", value: "page"),
                       URLQueryItem(name: "cmnamespace", value: "0"), URLQueryItem(name: "cmlimit", value: "50")],
                      parse: { obj in
                          guard let q = obj["query"] as? [String: Any], let members = q["categorymembers"] as? [[String: Any]] else { return nil }
                          return members.compactMap { $0["title"] as? String }
                      }) { titles in
            if let titles = titles, !titles.isEmpty { done(wikisourceBooks(titles: titles, limit: limit)); return }
            searchWikisource(name) { list, _ in done(Array(list.prefix(limit))) }
        }
    }

    // MARK: - Thể loại (kệ sách theo nội dung)

    /// Một thể loại hiển thị thành kệ ngang ở tab Sách và thành lưới khi bấm vào.
    struct Category {
        enum Region { case vietnam, world }
        let id: String
        let title: String
        let region: Region
        let topic: String      // Wikisource: tên thể loại; Gutenberg: chủ đề
    }

    static let categories: [Category] = [
        Category(id: "vn-novel", title: L("Tiểu thuyết Việt Nam"), region: .vietnam, topic: "Tiểu thuyết"),
        Category(id: "vn-short", title: L("Truyện ngắn Việt Nam"), region: .vietnam, topic: "Truyện ngắn"),
        Category(id: "vn-poem", title: L("Thơ Việt Nam"), region: .vietnam, topic: "Thơ"),
        Category(id: "vn-folk", title: L("Truyện dân gian"), region: .vietnam, topic: "Truyện dân gian"),
        Category(id: "w-fiction", title: L("Tiểu thuyết và văn học"), region: .world, topic: "fiction"),
        Category(id: "w-children", title: L("Trẻ em & Thanh thiếu niên"), region: .world, topic: "children"),
        Category(id: "w-nonfiction", title: L("Phi hư cấu"), region: .world, topic: "philosophy"),
        Category(id: "w-biography", title: L("Tiểu sử - Hồi ức"), region: .world, topic: "biography"),
        Category(id: "w-scifi", title: L("Khoa học viễn tưởng"), region: .world, topic: "science fiction"),
        Category(id: "w-mystery", title: L("Trinh thám"), region: .world, topic: "detective"),
        Category(id: "w-horror", title: L("Kinh dị"), region: .world, topic: "horror")
    ]

    private static let catDayKey = "books.cat.day"
    private static func catDataKey(_ id: String) -> String { return "books.cat.data." + id }

    /// Sách của một thể loại, lưu theo ngày (mỗi ngày đổi trang kết quả cho mới). `completion` trên main.
    static func books(in category: Category, completion: @escaping ([OnlineBook]) -> Void) {
        let d = UserDefaults.standard
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        if d.integer(forKey: catDayKey + "." + category.id) == day, let data = d.data(forKey: catDataKey(category.id)),
           let cached = try? JSONDecoder().decode([OnlineBook].self, from: data), !cached.isEmpty {
            completion(cached)
            return
        }
        let finish: ([OnlineBook]) -> Void = { list in
            if !list.isEmpty, let data = try? JSONEncoder().encode(list) {
                d.set(day, forKey: catDayKey + "." + category.id)
                d.set(data, forKey: catDataKey(category.id))
            }
            completion(list)
        }
        switch category.region {
        case .vietnam:
            wikisourceCategory(category.topic, limit: 30, done: finish)
        case .world:
            var g = URLComponents(string: "https://gutendex.com/books")!
            g.queryItems = [URLQueryItem(name: "topic", value: category.topic), URLQueryItem(name: "page", value: String(day % 3 + 1))]
            var o = URLComponents(string: "https://www.gutenberg.org/ebooks/search.opds/")!
            o.queryItems = [URLQueryItem(name: "query", value: category.topic)]
            fetchGutenberg(gutendex: g.url, opds: o.url, limit: 30) { list, _ in finish(list) }
        }
    }

    // MARK: - Tải về

    /// Tải EPUB về tệp tạm (đuôi .epub); `completion` trên main trả URL tạm hoặc thông báo lỗi.
    static func download(_ book: OnlineBook, completion: @escaping (URL?, String?) -> Void) {
        let task = URLSession.shared.downloadTask(with: request(book.url, timeout: 120)) { tmp, response, error in
            func fail(_ message: String) { DispatchQueue.main.async { completion(nil, message) } }
            guard let tmp = tmp, error == nil else { fail(L("Không tải được sách. Kiểm tra mạng rồi thử lại.")); return }
            if let http = response as? HTTPURLResponse, http.statusCode != 200 { fail(L("Nguồn sách từ chối hoặc chưa có bản EPUB cho sách này.")); return }
            let dest = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString + ".epub")
            do { try FileManager.default.moveItem(at: tmp, to: dest) } catch { fail(L("Không lưu được tệp sách.")); return }
            // EPUB là tệp zip, bắt đầu bằng "PK"; không phải thì đó là trang lỗi chứ không phải sách.
            guard let h = try? FileHandle(forReadingFrom: dest) else { fail(L("Không đọc được tệp sách.")); return }
            let head = h.readData(ofLength: 2)
            h.closeFile()
            guard head == Data([0x50, 0x4B]) else {
                try? FileManager.default.removeItem(at: dest)
                fail(L("Nguồn sách trả về dữ liệu không phải EPUB."))
                return
            }
            DispatchQueue.main.async { completion(dest, nil) }
        }
        task.resume()
    }
}

/// Đọc sách online (bản tạm, không lưu) hoặc lưu vào thư viện.
enum BookDownloader {
    private static var busy = false

    /// Bấm một sách trên mạng: mở đọc ngay bằng bản tạm.
    static func read(_ book: OnlineBook, from vc: UIViewController) {
        fetch(book, temporary: true) { [weak vc] record in
            guard let vc = vc else { return }
            BookReader.open(record, from: vc)
        }
    }

    /// Hộp chọn (giữ lâu / từ kết quả tìm): thông tin giấy phép + Đọc ngay / Lưu vào Sách.
    static func present(_ book: OnlineBook, from vc: UIViewController) {
        guard !busy else { return }
        let message = [book.author, book.source, book.note].filter { !$0.isEmpty }.joined(separator: "\n")
        let alert = UIAlertController(title: book.title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("Đọc ngay"), style: .default) { [weak vc] _ in
            guard let vc = vc else { return }
            read(book, from: vc)
        })
        alert.addAction(UIAlertAction(title: L("Lưu vào Sách"), style: .default) { _ in
            fetch(book, temporary: false) { _ in Toast.show(L("Đã thêm vào Sách")) }
        })
        alert.addAction(UIAlertAction(title: L("Huỷ"), style: .cancel, handler: nil))
        vc.present(alert, animated: true, completion: nil)
    }

    private static func fetch(_ book: OnlineBook, temporary: Bool, done: @escaping (BookRecord) -> Void) {
        guard !busy else { return }
        busy = true
        Toast.show(L("Đang tải sách…"))
        BookSources.download(book) { file, error in
            busy = false
            guard let file = file else { Toast.show(error ?? L("Không tải được sách.")); return }
            defer { try? FileManager.default.removeItem(at: file) }
            do {
                let record = try BookStore.shared.add(from: file, title: book.title, author: book.author.isEmpty ? nil : book.author,
                                                      source: book.source, temporary: temporary)
                done(record)
            } catch let e as BookError {
                Toast.show(e.message)
            } catch {
                Toast.show(L("Không đọc được tệp sách này"))
            }
        }
    }
}
