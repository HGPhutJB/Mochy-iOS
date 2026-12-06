import Foundation

/// Một cuốn sách tìm được trên mạng (chỉ nguồn công khai, tải về dạng EPUB).
struct OnlineBook {
    let title: String
    let author: String
    let source: String      // tên nguồn hiển thị
    let note: String        // giấy phép / ghi chú hiển thị khi xác nhận tải
    let language: String
    let url: URL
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

    private static func gutenbergBook(id: String, title: String, author: String, language: String, link: String?) -> OnlineBook? {
        guard let url = URL(string: link ?? "https://www.gutenberg.org/ebooks/\(id).epub3.images") else { return nil }
        return OnlineBook(title: title, author: author, source: gutenbergName,
                          note: L("Sách thuộc phạm vi công cộng tại Hoa Kỳ."), language: language, url: url)
    }

    private static func searchGutenberg(_ query: String, done: @escaping ([OnlineBook], Bool) -> Void) {
        var c = URLComponents(string: "https://gutendex.com/books")!
        c.queryItems = [URLQueryItem(name: "search", value: query)]
        guard let url = c.url else { done([], true); return }
        URLSession.shared.dataTask(with: request(url)) { data, _, _ in
            var out: [OnlineBook] = []
            var ok = false
            if let data = data,
               let obj = (try? JSONSerialization.jsonObject(with: data, options: [])) as? [String: Any],
               let results = obj["results"] as? [[String: Any]] {
                ok = true
                for b in results.prefix(15) {
                    guard let id = b["id"] as? Int, let title = b["title"] as? String, (b["copyright"] as? Bool) != true else { continue }
                    let authors = (b["authors"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }.map(flipName)
                    let formats = b["formats"] as? [String: String] ?? [:]
                    let lang = (b["languages"] as? [String])?.first ?? ""
                    if let book = gutenbergBook(id: String(id), title: title, author: authors.joined(separator: ", "),
                                                language: lang, link: formats["application/epub+zip"]) { out.append(book) }
                }
            }
            // Gutendex lỗi hoặc không ra gì: hỏi thêm nguồn OPDS chính thức của Project Gutenberg.
            if ok && !out.isEmpty { DispatchQueue.main.async { done(out, false) }; return }
            searchGutenbergOPDS(query, done: done)
        }.resume()
    }

    /// Dự phòng khi Gutendex lỗi: nguồn OPDS chính thức của Project Gutenberg.
    private static func searchGutenbergOPDS(_ query: String, done: @escaping ([OnlineBook], Bool) -> Void) {
        var c = URLComponents(string: "https://www.gutenberg.org/ebooks/search.opds/")!
        c.queryItems = [URLQueryItem(name: "query", value: query)]
        guard let url = c.url else { DispatchQueue.main.async { done([], true) }; return }
        URLSession.shared.dataTask(with: request(url)) { data, _, _ in
            var out: [OnlineBook] = []
            var ok = false
            if let data = data, let xml = String(data: data, encoding: .utf8), xml.contains("<feed") {
                ok = true
                for m in HTMLText.matches("<entry>(.*?)</entry>", in: xml) {
                    guard let idMatch = HTMLText.matches("/ebooks/(\\d+)\\.opds", in: m[0]).first,
                          let title = HTMLText.matches("<title>(.*?)</title>", in: m[0]).first.map({ HTMLText.decode($0[0]) }),
                          !title.isEmpty else { continue }
                    let author = HTMLText.matches("<content[^>]*>(.*?)</content>", in: m[0]).first.map { HTMLText.decode($0[0]) } ?? ""
                    if let book = gutenbergBook(id: idMatch[0], title: title, author: author, language: "", link: nil) { out.append(book) }
                    if out.count >= 15 { break }
                }
            }
            DispatchQueue.main.async { done(out, !ok) }
        }.resume()
    }

    // MARK: - Wikisource tiếng Việt

    private static func searchWikisource(_ query: String, done: @escaping ([OnlineBook], Bool) -> Void) {
        var c = URLComponents(string: "https://vi.wikisource.org/w/api.php")!
        c.queryItems = [URLQueryItem(name: "action", value: "query"), URLQueryItem(name: "list", value: "search"),
                        URLQueryItem(name: "srsearch", value: query), URLQueryItem(name: "srnamespace", value: "0"),
                        URLQueryItem(name: "srlimit", value: "20"), URLQueryItem(name: "format", value: "json")]
        guard let url = c.url else { DispatchQueue.main.async { done([], true) }; return }
        URLSession.shared.dataTask(with: request(url)) { data, _, _ in
            var out: [OnlineBook] = []
            var ok = false
            if let data = data,
               let obj = (try? JSONSerialization.jsonObject(with: data, options: [])) as? [String: Any],
               let q = obj["query"] as? [String: Any], let hits = q["search"] as? [[String: Any]] {
                ok = true
                let titles = hits.compactMap { $0["title"] as? String }
                // Trang gốc của tác phẩm (không có "/") lên trước: xuất EPUB trang gốc sẽ gồm cả các chương con.
                let sorted = titles.filter { !$0.contains("/") } + titles.filter { $0.contains("/") }
                for t in sorted.prefix(12) {
                    var e = URLComponents(string: "https://ws-export.wmcloud.org/")!
                    e.queryItems = [URLQueryItem(name: "format", value: "epub"), URLQueryItem(name: "lang", value: "vi"),
                                    URLQueryItem(name: "page", value: t)]
                    guard let link = e.url else { continue }
                    out.append(OnlineBook(title: t, author: "", source: wikisourceName,
                                          note: L("Văn bản trên Wikisource (phạm vi công cộng hoặc giấy phép mở), xuất EPUB bằng công cụ của Wikimedia."),
                                          language: "vi", url: link))
                }
            }
            DispatchQueue.main.async { done(out, !ok) }
        }.resume()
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
