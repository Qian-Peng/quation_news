import Foundation

struct BlockBeatsError: LocalizedError {
 let code: Int
 var errorDescription: String? { "BlockBeats 接口错误（\(code)），请检查密钥、套餐额度或稍后重试。" }
}
struct BlockBeatsPage {
 let items: [News]
 let count: Int
 private struct Envelope: Decodable {
  let status: Int
  let data: Payload?
  struct Payload: Decodable { let page: Int; let data: [Item] }
  struct Item: Decodable { let id: Int; let title: String; let content: String; let link: String; let create_time: String }
 }
 static func decode(_ data: Data, important: Bool) throws -> Self {
  let envelope = try JSONDecoder().decode(Envelope.self, from: data)
  guard envelope.status == 0 else { throw BlockBeatsError(code: envelope.status) }
  guard let payload = envelope.data else { throw URLError(.cannotParseResponse) }
  let dateParser = DateFormatter(); dateParser.locale = Locale(identifier: "en_US_POSIX")
  dateParser.timeZone = TimeZone(secondsFromGMT: 8 * 3600); dateParser.dateFormat = "yyyy-MM-dd HH:mm:ss"; dateParser.isLenient = false
  let iso = ISO8601DateFormatter()
  let news = try payload.data.map { item -> News in
   guard item.id > 0, let date = dateParser.date(from: item.create_time), let url = URL(string: item.link), url.scheme == "https" else { throw URLError(.cannotParseResponse) }
   return News(no: item.id, time: iso.string(from: date), channels: [important ? "blockbeats_important" : "blockbeats"], source: "律动 BlockBeats", title: plainText(item.title), body: plainText(item.content), url: item.link, provider: "blockbeats", isImportant: important)
  }
  return Self(items: news, count: payload.data.count)
 }
 // No HTML renderer: prevent remote images/scripts and keep parsing off AppKit's main thread.
 static func plainText(_ html: String) -> String {
  var s = html.replacingOccurrences(of: "(?is)<(script|style)\\b[^>]*>.*?</\\1\\s*>", with: "", options: .regularExpression)
  s = s.replacingOccurrences(of: "(?i)<br\\s*/?>|</(?:p|div|li)\\s*>", with: "\n", options: .regularExpression)
  s = s.replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
  let regex = try! NSRegularExpression(pattern: "&#(x[0-9a-fA-F]+|[0-9]+);")
  for match in regex.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() {
   guard let capture = Range(match.range(at: 1), in: s), let full = Range(match.range, in: s) else { continue }
   let token = String(s[capture]); let hex = token.hasPrefix("x")
   if let value = UInt32(hex ? String(token.dropFirst()) : token, radix: hex ? 16 : 10), let scalar = UnicodeScalar(value) { s.replaceSubrange(full, with: String(scalar)) }
  }
  for (entity, value) in [("&nbsp;", " "), ("&quot;", "\""), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")] { s = s.replacingOccurrences(of: entity, with: value) }
  return s.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "\n")
 }
}

struct BlockBeatsCatchUp {
 let previous: Set<String>?
 var page = 1
 var received: [News] = []
 mutating func append(_ batch: BlockBeatsPage) -> Bool {
  received += batch.items; page += 1
  return previous == nil || batch.count < 50 || batch.items.contains { previous!.contains($0.id) }
 }

}

actor BlockBeatsClient {
 private let session: URLSession = {
  let config = URLSessionConfiguration.ephemeral
  config.timeoutIntervalForRequest = 20; config.timeoutIntervalForResource = 30
  return URLSession(configuration: config)
 }()
 private var nextRequest = Date.distantPast
 func fetch(page: Int, important: Bool, apiKey: String) async throws -> BlockBeatsPage {
  let delay = nextRequest.timeIntervalSinceNow
  if delay > 0 { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
  try Task.checkCancellation()
  nextRequest = Date().addingTimeInterval(1.1)
  var components = URLComponents(string: "https://api-pro.theblockbeats.info/v1/newsflash")!
  components.queryItems = [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "size", value: "50"), URLQueryItem(name: "lang", value: "cn")]
  if important { components.queryItems!.append(URLQueryItem(name: "type", value: "important")) }
  var request = URLRequest(url: components.url!); request.setValue(apiKey, forHTTPHeaderField: "api-key")
  let (data, response) = try await session.data(for: request)
  guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
  if http.statusCode == 429 {
   let seconds = Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 300
   nextRequest = Date().addingTimeInterval(min(86400, max(60, seconds)))
  }
  guard http.statusCode == 200 else { throw BlockBeatsError(code: http.statusCode) }
  return try BlockBeatsPage.decode(data, important: important)
 }
}
