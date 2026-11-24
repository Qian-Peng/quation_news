import Foundation
@main struct Performance {
 static func main() throws {
  let fixture = #"{"no":1,"time":"2026-11-24T00:00:00.000Z","channels":["main"],"source":"Test","zh":"中文快讯","coins":[],"url":"https://eqn.news/main/1"}"#
  let sample = try JSONDecoder().decode(News.self, from: Data(fixture.utf8))
  let rows = (0..<300).map { i -> News in var n = sample; n.no = i; return n }
  let start = Date()
  var state = FeedState()
  for _ in 0..<10 { _ = state.ingest(rows, notify: false) }
  let duration = Date().timeIntervalSince(start)
  print(String(format: "300 rows × 10 merges: %.3f seconds", duration))
  if CommandLine.arguments.contains("--check") { precondition(duration < 0.5, "Feed merging blocks UI for too long") }
 }
}
