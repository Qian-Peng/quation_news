import Foundation
@main struct CoreTests {
 static func main() throws {
  let raw = #"{"items":[{"no":1,"time":"2026-11-24T00:00:00.000Z","channels":["main","binance"],"source":"Test","zh":"中文快讯","en":"News","coins":["BTC"],"url":"https://eqn.news/main/1","ai":null}],"next_cursor":null}"#
  let page = try JSONDecoder().decode(NewsPage.self, from: Data(raw.utf8))
  let one = page.items[0]
  assert(one.title == "中文快讯")
  assert(one.date.timeIntervalSince1970 == 1795478400)
  assert(one.displayTime == "11-24 08:00:00")
  var changedTime = one
  changedTime.time = "2026-11-24T01:02:03Z"
  assert(changedTime.displayTime == "11-24 09:02:03")
  assert(changedTime.date.timeIntervalSince1970 == 1795482123)
  let roundtrip = try JSONDecoder().decode(News.self, from: JSONEncoder().encode(changedTime))
  assert(roundtrip == changedTime, "derived time must survive round-trip")
  let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(changedTime)) as! [String: Any]
  assert(encoded["date"] == nil && encoded["displayTime"] == nil, "derived values are not API fields")
  changedTime.time = "invalid"
  assert(changedTime.displayTime == "时间未知" && changedTime.date == .distantPast)
  var state = FeedState()
  assert(state.ingest([one], notify: false).isEmpty, "initial history must be silent")
  assert(state.ingest([one], notify: true).isEmpty, "cross-channel duplicates must be silent")
  var two = one; two.no = 2
  assert(state.ingest([two], notify: true).map(\.no) == [2])
  assert(state.ingest([two], notify: true).isEmpty)
  assert(state.items.count == 2)
  var newer = one; newer.no = 3; newer.time = "2026-11-24T01:00:00Z"
  _ = state.ingest([newer], notify: false)
  assert(state.items.map(\.no) == [3, 2, 1], "cached timestamps preserve ordering and ID tie-break")
  assert(one.matches(coins: "eth, BTC", keyword: "中文"))
  assert(!one.matches(coins: "ETH", keyword: ""))
  assert(!one.matches(coins: "", keyword: "missing"))
  let now = Date()
  let p = AlertPolicy(banners: false, sound: true, paused: false, mutedUntil: now.addingTimeInterval(60))
  assert(!p.playSound(at: now)); assert(!p.showBanner)
  assert(p.playSound(at: now.addingTimeInterval(61)))
  let paused = AlertPolicy(banners: true, sound: true, paused: true, mutedUntil: .distantPast)
  assert(!paused.showBanner && !paused.playSound(at: now))
  var catchup = CatchUp(previous: ["equation:1"])
  var three = one; three.no = 3
  assert(!catchup.append(NewsPage(items: [three, two], next_cursor: "older")))
  assert(catchup.cursor == "older" && catchup.received.count == 2)
  assert(catchup.append(NewsPage(items: [one], next_cursor: "even-older")))
  assert(catchup.received.map(\.no) == [3, 2, 1])
  var initial = CatchUp(previous: nil)
  assert(initial.append(NewsPage(items: [three], next_cursor: "older")))
  var empty = CatchUp(previous: ["equation:1"])
  assert(empty.append(NewsPage(items: [], next_cursor: nil)))
  print("PASS: decoding, UTC date, silent baseline, dedup, filters, independent notification and mute policy")
 }
}
