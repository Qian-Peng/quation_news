import Foundation

struct Channel: Identifiable {
 let id: String; let name: String
 static let all: [Channel] = [
  ("main","方程式新闻"),("tradfi","方程式财经"),("binance","币安公告"),("korea","韩所监控"),
  ("tier2","二线交易所"),("tier3","三线交易所"),("alpha","币安 Alpha"),("hl","Hyperliquid"),
  ("earn","理财提醒"),("pricechange","价格异动"),("major","加密重大行情"),("tfmoves","美股重大行情"),
  ("oi","OI 价格异动"),("cz","CZ & 何一"),("elon","马斯克重要推文")
 ].map { Channel(id: $0.0, name: $0.1) }
 static func name(_ key: String) -> String { all.first { $0.id == key }?.name ?? key }
}
struct NewsPage: Decodable { let items: [News]; let next_cursor: String? }
struct News: Codable, Identifiable, Equatable {
 var no: Int
 var time: String { didSet { updateTime() } }
 private(set) var date: Date = .distantPast
 private(set) var displayTime: String = ""
 var channels: [String]; var source: String?
 var zh: String?; var en: String?; var coins: [String]?; var url: String; var ai: AI?
 var id: Int { no }
 var title: String { (zh?.isEmpty == false ? zh : en) ?? "快讯" }
 // Derived values are cached once on decoding, never parsed during sorting or scrolling.
 enum CodingKeys: String, CodingKey { case no, time, channels, source, zh, en, coins, url, ai }
 init(from decoder: Decoder) throws {
  let c = try decoder.container(keyedBy: CodingKeys.self)
  no = try c.decode(Int.self, forKey: .no)
  time = try c.decode(String.self, forKey: .time)
  channels = try c.decode([String].self, forKey: .channels)
  source = try c.decodeIfPresent(String.self, forKey: .source)
  zh = try c.decodeIfPresent(String.self, forKey: .zh)
  en = try c.decodeIfPresent(String.self, forKey: .en)
  coins = try c.decodeIfPresent([String].self, forKey: .coins)
  url = try c.decode(String.self, forKey: .url)
  ai = try c.decodeIfPresent(AI.self, forKey: .ai)
  updateTime()
 }
 private mutating func updateTime() {
  let value = NewsTime.parse(time)
  date = value.0; displayTime = value.1
 }
 var safeURL: URL? { guard let u = URL(string: url), u.scheme == "https", u.host != nil else { return nil }; return u }
 func matches(coins filter: String, keyword: String) -> Bool {
  let wanted = filter.uppercased().components(separatedBy: CharacterSet(charactersIn: ",， ")).filter { !$0.isEmpty }
  let coinMatch = wanted.isEmpty || !(Set(wanted).intersection((coins ?? []).map { $0.uppercased() })).isEmpty
  let word = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
  return coinMatch && (word.isEmpty || "\(zh ?? "") \(en ?? "")".localizedCaseInsensitiveContains(word))
 }
 struct AI: Codable, Equatable {
  var summary: Summary?; var overview: Overview?
  struct Summary: Codable, Equatable { var points: [Point]? }
  struct Point: Codable, Equatable { var zh: String?; var en: String? }
  struct Overview: Codable, Equatable { var status: String?; var zh: Language? }
  struct Language: Codable, Equatable { var paragraphs: [Paragraph]? }
  struct Paragraph: Codable, Equatable { var text: String }
 }
}
struct FeedState {
 var items: [News] = []
 private var seen: Set<Int> = []
 mutating func ingest(_ incoming: [News], notify: Bool) -> [News] {
  var fresh: [News] = []
  var mapped = Dictionary(uniqueKeysWithValues: items.map { ($0.no, $0) })
  for news in incoming {
   if seen.insert(news.no).inserted && notify { fresh.append(news) }
   mapped[news.no] = news
  }
  items = Array(mapped.values).sorted { $0.date == $1.date ? $0.no > $1.no : $0.date > $1.date }.prefix(300).map { $0 }
  return fresh.sorted { $0.date < $1.date }
 }
}
struct AlertPolicy {
 var banners: Bool; var sound: Bool; var paused: Bool; var mutedUntil: Date
 var showBanner: Bool { banners && !paused }
 func playSound(at now: Date) -> Bool { sound && !paused && now >= mutedUntil }
}

// A catch-up is resumable between polling turns, so a busy channel cannot starve others.
struct CatchUp {
 let previous: Set<Int>?
 var cursor: String?
 var received: [News] = []
 var firstETag: String?
 mutating func append(_ page: NewsPage) -> Bool {
  received += page.items
  let done = previous == nil || page.items.isEmpty || page.items.contains { previous!.contains($0.no) } || page.next_cursor == nil
  cursor = page.next_cursor
  return done
 }

}

// Shared formatters are protected because API decoding can run off the main thread.
enum NewsTime {
 private static let lock = NSLock()
 private static let fractional: ISO8601DateFormatter = {
  let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
 }()
 private static let standard = ISO8601DateFormatter()
 private static let display: DateFormatter = {
  let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
  f.timeZone = TimeZone(identifier: "Asia/Shanghai"); f.dateFormat = "MM-dd HH:mm:ss"; return f
 }()
 static func parse(_ text: String) -> (Date, String) {
  lock.lock(); defer { lock.unlock() }
  guard let date = fractional.date(from: text) ?? standard.date(from: text) else { return (.distantPast, "时间未知") }
  return (date, display.string(from: date))
 }
 static func format(_ date: Date) -> String {
  lock.lock(); defer { lock.unlock() }
  return display.string(from: date)
 }
}
