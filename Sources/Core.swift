import Foundation

struct Channel: Identifiable {
 let id: String; let name: String
 static let all: [Channel] = [
  ("main","方程式新闻"),("tradfi","方程式财经"),("binance","币安公告"),("korea","韩所监控"),
  ("tier2","二线交易所"),("tier3","三线交易所"),("alpha","币安 Alpha"),("hl","Hyperliquid"),
  ("earn","理财提醒"),("pricechange","价格异动"),("major","加密重大行情"),("tfmoves","美股重大行情"),
  ("oi","OI 价格异动"),("cz","CZ & 何一"),("elon","马斯克重要推文"),("blockbeats","BlockBeats 快讯"),("blockbeats_important","BlockBeats 重要")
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
 var provider = "equation"
 var body: String?
 var isImportant = false
 var id: String { provider == "blockbeats" ? "\(provider):\(channels.first ?? "blockbeats"):\(no)" : "\(provider):\(no)" }
 var title: String { (zh?.isEmpty == false ? zh : en) ?? "快讯" }
 // Derived values are cached once on decoding, never parsed during sorting or scrolling.
 enum CodingKeys: String, CodingKey { case no, time, channels, source, zh, en, coins, url, ai, provider, body, isImportant }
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
  provider = try c.decodeIfPresent(String.self, forKey: .provider) ?? "equation"
  body = try c.decodeIfPresent(String.self, forKey: .body)
  isImportant = try c.decodeIfPresent(Bool.self, forKey: .isImportant) ?? false
  updateTime()
 }
 init(no: Int, time: String, channels: [String], source: String, title: String, body: String, url: String, provider: String, isImportant: Bool) {
  self.no = no; self.time = time; self.channels = channels; self.source = source
  self.zh = title; self.en = nil; self.coins = nil; self.ai = nil; self.body = body
  self.url = url; self.provider = provider; self.isImportant = isImportant; updateTime()
 }
 private mutating func updateTime() {
  let value = NewsTime.parse(time)
  date = value.0; displayTime = value.1
 }
 var safeURL: URL? { guard let u = URL(string: url), u.scheme == "https", u.host != nil else { return nil }; return u }
 func matches(coins filter: String, keyword: String) -> Bool {
  let wanted = filter.uppercased().components(separatedBy: CharacterSet(charactersIn: ",， ")).filter { !$0.isEmpty }
  let text = "\(zh ?? "") \(en ?? "") \(body ?? "")"
  let tokens = Set(text.uppercased().components(separatedBy: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789").inverted).filter { !$0.isEmpty })
  let available = provider == "blockbeats" ? tokens : Set((coins ?? []).map { $0.uppercased() })
  let coinMatch = wanted.isEmpty || !Set(wanted).intersection(available).isEmpty
  let word = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
  return coinMatch && (word.isEmpty || text.localizedCaseInsensitiveContains(word))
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
 private var seen: Set<String> = []
 mutating func ingest(_ incoming: [News], notify: Bool) -> [News] {
  var fresh: [News] = []
  var mapped = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
  for news in incoming {
   if seen.insert(news.id).inserted && notify { fresh.append(news) }
   var merged = news
   if news.provider != "blockbeats", let old = mapped[news.id] {
    merged.channels = Array(Set(old.channels + news.channels)).sorted()
    merged.isImportant = old.isImportant || news.isImportant
   }
   mapped[news.id] = merged
  }
  items = Array(mapped.values).sorted {
   if $0.date != $1.date { return $0.date > $1.date }
   if $0.no != $1.no { return $0.no > $1.no }
   return $0.id > $1.id
  }.prefix(300).map { $0 }
  return fresh.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
 }
}
struct AlertPolicy {
 var banners: Bool; var sound: Bool; var paused: Bool; var mutedUntil: Date
 var showBanner: Bool { banners && !paused }
 func playSound(at now: Date) -> Bool { sound && !paused && now >= mutedUntil }
}

// A catch-up is resumable between polling turns, so a busy channel cannot starve others.
struct CatchUp {
 let previous: Set<String>?
 var cursor: String?
 var received: [News] = []
 var firstETag: String?
 mutating func append(_ page: NewsPage) -> Bool {
  received += page.items
  let done = previous == nil || page.items.isEmpty || page.items.contains { previous!.contains($0.id) } || page.next_cursor == nil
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
