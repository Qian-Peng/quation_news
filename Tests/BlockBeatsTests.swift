import Foundation
@main struct BlockBeatsTests {
 static func main() throws {
  let json = #"{"status":0,"message":"","data":{"page":1,"data":[{"id":1,"title":"BTC 最新消息","content":"<p>价格 &amp; 市场</p><p>ETH &#x4E0A;&#28072;</p><script>bad()</script>","link":"https://m.theblockbeats.info/flash/1","create_time":"2026-11-27 16:33:16"}]}}"#
  let all = try BlockBeatsPage.decode(Data(json.utf8), important: false)
  let important = try BlockBeatsPage.decode(Data(json.utf8), important: true)
  let n = all.items[0]
  assert(n.id == "blockbeats:1")
  assert(n.displayTime == "11-27 16:33:16")
  assert(n.time.hasPrefix("2026-11-27T08:33:16"))
  assert(n.body == "价格 & 市场\nETH 上涨")
  assert(n.matches(coins: "ETH", keyword: "市场"))
  assert(!n.matches(coins: "BT", keyword: ""))
  var adjacent = n; adjacent.zh = "BTC突破10万美元"; adjacent.body = "ETH上涨，WBTC下跌"
  assert(adjacent.matches(coins: "BTC", keyword: ""), "Chinese-adjacent tickers must match")
  assert(adjacent.matches(coins: "ETH", keyword: ""))
  adjacent.zh = "WBTC突破"; adjacent.body = nil
  assert(!adjacent.matches(coins: "BTC", keyword: ""), "ticker substring must not match")
  assert(important.items[0].isImportant && !n.isImportant)
  let eq = try JSONDecoder().decode(News.self, from: Data(#"{"no":1,"time":"2026-11-27T08:33:16Z","channels":["main"],"zh":"方程式","url":"https://eqn.news/main/1"}"#.utf8))
  var feed = FeedState()
  _ = feed.ingest([eq], notify: false)
  assert(feed.ingest([n], notify: true).count == 1, "source IDs must not collide")
  assert(feed.ingest(important.items, notify: true).isEmpty, "same story across subscriptions only alerts once")
  assert(feed.ingest(important.items, notify: true).isEmpty, "polling the same subscription must not alert again")
  _ = feed.ingest(all.items, notify: true)
  let merged = feed.items.first { $0.id == n.id }!
  assert(merged.isImportant)
  assert(Set(merged.channels) == ["blockbeats", "blockbeats_important"])
  assert(feed.items.first { $0.id == important.items[0].id }!.isImportant)
  assert(feed.items.count == 2)
  let expectedOrder = [eq.id, n.id]
  for _ in 0..<20 {
   _ = feed.ingest([n] + important.items, notify: true)
   assert(feed.items.map(\.id) == expectedOrder, "equal date/number subscriptions must keep stable order")
  }
  var reverse = FeedState()
  assert(reverse.ingest(important.items, notify: true).count == 1)
  assert(reverse.ingest(all.items, notify: true).isEmpty)
  assert(reverse.items.count == 1 && reverse.items[0].isImportant)
  assert(Set(reverse.items[0].channels) == ["blockbeats", "blockbeats_important"])
  do {
   _ = try BlockBeatsPage.decode(Data(#"{"status":100,"message":"Missing API key","data":null}"#.utf8), important: false)
   assertionFailure("application errors must not become an empty successful baseline")
  } catch { assert(error is BlockBeatsError) }
  print("PASS: BlockBeats adapter, dates, HTML, filters, source identity, merged subscription tags and single notification")
 }
}
