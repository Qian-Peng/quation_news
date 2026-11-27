import AppKit
import SwiftUI
import UserNotifications

@MainActor final class Monitor: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
 @Published var items: [News] = [] { didSet { updateVisibleItems() } }
 @Published private(set) var visibleItems: [News] = []
 @Published var selected: Set<String> = ["main"] { didSet { save(); subscriptionChanged(); updateVisibleItems() } }
 @Published var banners = true { didSet { save() } }
 @Published var sound = false { didSet { save() } }
 @Published var paused = false { didSet { save() } }
 @Published var mutedUntil = Date.distantPast { didSet { save() } }
 @Published var coinFilter = "" { didSet { save(); updateVisibleItems() } }
 @Published var keyword = "" { didSet { save(); updateVisibleItems() } }
 @Published var windowOpacity = 1.0 { didSet { save(); windowOpacityChanged?(windowOpacity) } }
 @Published var floating = false { didSet { save(); windowLevelChanged?(floating) } }
 @Published var connection = "正在连接"
 @Published var lastSync: Date?
 @Published var errorText = ""
 @Published var notificationStatus = "尚未检查"
 @Published var wsConnected = false
 @Published var blockBeatsKeyStatus = "未配置"
 @Published var blockBeatsInterval = 300.0 { didSet { save() } }
 private var blockBeatsKey = ""
 private let blockBeatsClient = BlockBeatsClient()
 private var blockBeatsTask: Task<Void, Never>?
 private var blockBeatsCatchups: [String: BlockBeatsCatchUp] = [:]
 var windowOpacityChanged: ((Double) -> Void)?
 var windowLevelChanged: ((Bool) -> Void)?
 private var feed = FeedState()
 private var baselines: [String: Set<String>] = [:]
 private var catchups: [String: CatchUp] = [:]
 private var etags: [String: String] = [:]
 private var due: [String: Date] = [:]
 private var channelErrors: [String: String] = [:]
 private var generation = 0
 private var nextRequest = Date.distantPast
 private var restTask: Task<Void, Never>?
 private var socketTask: Task<Void, Never>?
 private var heartbeat: Task<Void, Never>?
 private var socket: URLSessionWebSocketTask?
 private var lastFrame = Date()
 private var loadingPreferences = true
 private let defaults = UserDefaults.standard
 private let session = URLSession(configuration: { let c = URLSessionConfiguration.default; c.timeoutIntervalForRequest = 20; c.timeoutIntervalForResource = 40; return c }())
 var policy: AlertPolicy { AlertPolicy(banners: banners, sound: sound, paused: paused, mutedUntil: mutedUntil) }
 private func updateVisibleItems() {
  let filtered = items.filter { !$0.channels.allSatisfy { !selected.contains($0) } && $0.matches(coins: coinFilter, keyword: keyword) }
  if filtered != visibleItems { visibleItems = filtered }
 }
 override init() {
  super.init()
  if let values = defaults.stringArray(forKey: "channels") { selected = Set(values).intersection(Set(Channel.all.map(\.id))) }
  if defaults.object(forKey: "banners") != nil { banners = defaults.bool(forKey: "banners") }
  sound = defaults.bool(forKey: "sound"); paused = defaults.bool(forKey: "paused")
  floating = defaults.bool(forKey: "floating")
  if defaults.object(forKey: "windowOpacity") != nil { windowOpacity = min(1, max(0.45, defaults.double(forKey: "windowOpacity"))) }
  mutedUntil = Date(timeIntervalSince1970: defaults.double(forKey: "mutedUntil"))
  coinFilter = defaults.string(forKey: "coins") ?? ""; keyword = defaults.string(forKey: "keyword") ?? ""
  let interval = defaults.double(forKey: "blockBeatsInterval")
  if [60.0, 180, 300, 900, 1800].contains(interval) { blockBeatsInterval = interval }
  loadingPreferences = false
  UNUserNotificationCenter.current().delegate = self
 }
 func start() {
  refreshPermission()
  reloadBlockBeatsKey()
  startBlockBeats()
  restTask = Task { [weak self] in
   while !Task.isCancelled {
    guard let self else { return }
    let keys = self.selected.filter { !$0.hasPrefix("blockbeats") }.sorted { a, b in a == "main" ? b != "main" : (b == "main" ? false : a < b) }
    for key in keys where (self.due[key] ?? .distantPast) <= Date() {
     if Task.isCancelled { return }
     await self.fetchChannel(key)
    }
    let status = self.selected.isEmpty ? "未订阅频道" : (self.wsConnected ? "实时连接 · 其他频道轮询" : "REST 监控 · 实时连接重试中")
    if self.connection != status { self.connection = status }
    try? await Task.sleep(nanoseconds: 500_000_000)
   }
  }
  startSocket()
 }
 func stop() { blockBeatsTask?.cancel(); restTask?.cancel(); socketTask?.cancel(); heartbeat?.cancel(); socket?.cancel(with: .goingAway, reason: nil); session.invalidateAndCancel() }
 private func save() {
  guard !loadingPreferences else { return }
  defaults.set(blockBeatsInterval, forKey: "blockBeatsInterval")
  defaults.set(windowOpacity, forKey: "windowOpacity")
  defaults.set(Array(selected), forKey: "channels"); defaults.set(banners, forKey: "banners")
  defaults.set(sound, forKey: "sound"); defaults.set(paused, forKey: "paused")
  defaults.set(mutedUntil.timeIntervalSince1970, forKey: "mutedUntil"); defaults.set(floating, forKey: "floating")
  defaults.set(coinFilter, forKey: "coins"); defaults.set(keyword, forKey: "keyword")
 }
 private func subscriptionChanged() {
  guard !loadingPreferences else { return }
  generation += 1
  baselines = baselines.filter { selected.contains($0.key) }
  etags = etags.filter { selected.contains($0.key) }
  channelErrors = channelErrors.filter { selected.contains($0.key) }
  catchups = catchups.filter { selected.contains($0.key) }
  blockBeatsCatchups = blockBeatsCatchups.filter { selected.contains($0.key) }
  updateHealth()
  due = [:]
 }
 func refresh() { due = [:] }
 func toggleChannel(_ key: String) { if selected.contains(key) { selected.remove(key) } else { selected.insert(key) } }
 private func request(_ url: URL, etag: String? = nil) async throws -> (Data, HTTPURLResponse) {
  let wait = nextRequest.timeIntervalSinceNow
  if wait > 0 { try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
  try Task.checkCancellation()
  nextRequest = Date().addingTimeInterval(1.1)
  var r = URLRequest(url: url); r.setValue(etag, forHTTPHeaderField: "If-None-Match")
  let (data, response) = try await session.data(for: r)
  guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
  if http.statusCode == 429 {
   let seconds = Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 60
   nextRequest = Date().addingTimeInterval(max(15, seconds))
  }
  guard http.statusCode == 200 || http.statusCode == 304 else { throw NSError(domain: "EquationNews", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "接口返回 HTTP \(http.statusCode)"]) }
  return (data, http)
 }
 private func fetchChannel(_ key: String) async {
  let version = generation
  let previous = baselines[key]
  due[key] = Date().addingTimeInterval(15)
  do {
   var progress = catchups[key] ?? CatchUp(previous: previous)
   var finished = false
   for _ in 0..<3 {
    var c = URLComponents(string: "https://api.eqn.news/public/v1/news")!
    c.queryItems = [URLQueryItem(name: "channel", value: key), URLQueryItem(name: "limit", value: "50")]
    if let cursor = progress.cursor { c.queryItems!.append(URLQueryItem(name: "before", value: cursor)) }
    let (data, http) = try await request(c.url!, etag: progress.cursor == nil ? etags[key] : nil)
    guard version == generation, selected.contains(key) else { return }
    if http.statusCode == 304 { channelErrors[key] = nil; updateHealth(); lastSync = Date(); return }
    if progress.cursor == nil { progress.firstETag = http.value(forHTTPHeaderField: "ETag") }
    let page = try JSONDecoder().decode(NewsPage.self, from: data)
    if page.next_cursor != nil && page.next_cursor == progress.cursor { throw URLError(.cannotParseResponse) }
    finished = progress.append(page)
    catchups[key] = progress
    if finished { break }
   }
   guard finished else {
    due[key] = Date().addingTimeInterval(1)
    channelErrors[key] = "\(Channel.name(key))：正在补齐历史（已读取 \(progress.received.count) 条）"
    updateHealth(); return
   }
   guard version == generation else { return }
   let fresh = feed.ingest(progress.received, notify: previous != nil)
   baselines[key] = Set(progress.received.prefix(100).map(\.id))
   etags[key] = progress.firstETag
   catchups[key] = nil
   if items != feed.items { items = feed.items }; lastSync = Date(); channelErrors[key] = nil; updateHealth()
   notify(fresh.filter { $0.matches(coins: coinFilter, keyword: keyword) })
  } catch {
   if Task.isCancelled || version != generation || !selected.contains(key) { return }
   channelErrors[key] = "\(Channel.name(key))：\(error.localizedDescription)"
   updateHealth(); due[key] = Date().addingTimeInterval(30)
  }
 }
 private func updateHealth() {
  let message = channelErrors.values.sorted().joined(separator: "\n")
  if errorText != message { errorText = message }
 }
 func saveBlockBeatsKey(_ input: String) {
  do {
   try KeyStore.save(input)
   reloadBlockBeatsKey()
  } catch { blockBeatsKeyStatus = error.localizedDescription }
 }
 func reloadBlockBeatsKey() {
  guard blockBeatsKeyStatus != "正在读取钥匙串…" else { return }
  blockBeatsKeyStatus = "正在读取钥匙串…"
  Task {
   do {
    let value = try await Task.detached { try KeyStore.load() }.value
    blockBeatsKey = value ?? ""
    blockBeatsKeyStatus = blockBeatsKey.isEmpty ? "未配置" : "已保存在钥匙串"
    generation += 1; blockBeatsCatchups = [:]
    due["blockbeats"] = .distantPast; due["blockbeats_important"] = .distantPast
   } catch { blockBeatsKey = ""; blockBeatsKeyStatus = error.localizedDescription }
  }
 }
 private func startBlockBeats() {
  blockBeatsTask = Task { [weak self] in
   while !Task.isCancelled {
    guard let self else { return }
    for key in self.selected.filter({ $0.hasPrefix("blockbeats") }).sorted() where (self.due[key] ?? .distantPast) <= Date() {
     if Task.isCancelled { return }
     await self.fetchBlockBeats(key)
    }
    try? await Task.sleep(nanoseconds: 1_000_000_000)
   }
  }
 }
 private func fetchBlockBeats(_ key: String) async {
  let version = generation
  due[key] = Date().addingTimeInterval(blockBeatsInterval)
  guard !blockBeatsKey.isEmpty else {
   channelErrors[key] = "\(Channel.name(key))：\(blockBeatsKeyStatus)（可在设置中重试）"; updateHealth(); return
  }
  do {
   var progress = blockBeatsCatchups[key] ?? BlockBeatsCatchUp(previous: baselines[key])
   var complete = false
   for _ in 0..<3 {
    let page = try await blockBeatsClient.fetch(page: progress.page, important: key == "blockbeats_important", apiKey: blockBeatsKey)
    guard version == generation, selected.contains(key), !Task.isCancelled else { return }
    complete = progress.append(page); blockBeatsCatchups[key] = progress
    if complete { break }
   }
   guard complete else {
    due[key] = Date().addingTimeInterval(15)
    channelErrors[key] = "\(Channel.name(key))：正在分批补齐历史"
    updateHealth(); return
   }
   let fresh = feed.ingest(progress.received, notify: progress.previous != nil)
   baselines[key] = Set(progress.received.prefix(100).map(\.id))
   blockBeatsCatchups[key] = nil
   if items != feed.items { items = feed.items }
   lastSync = Date(); channelErrors[key] = nil; updateHealth()
   if blockBeatsKeyStatus != "已连接 · 密钥在钥匙串中" { blockBeatsKeyStatus = "已连接 · 密钥在钥匙串中" }
   notify(fresh.filter { $0.matches(coins: coinFilter, keyword: keyword) })
  } catch {
   guard version == generation, selected.contains(key), !Task.isCancelled else { return }
   channelErrors[key] = "\(Channel.name(key))：\(error.localizedDescription)"
   due[key] = Date().addingTimeInterval(max(300, blockBeatsInterval)); updateHealth()
  }
 }
 private func startSocket() {
  socketTask = Task { [weak self] in
   var retry: Double = 1
   while !Task.isCancelled {
    guard let self else { return }
    let ws = self.session.webSocketTask(with: URL(string: "wss://api.eqn.news/public/ws")!)
    self.socket = ws; ws.resume(); self.lastFrame = Date()
    self.heartbeat = Task { [weak self, weak ws] in
     while !Task.isCancelled {
      do {
       try await Task.sleep(nanoseconds: 30_000_000_000)
       guard let self, let ws else { return }
       if Date().timeIntervalSince(self.lastFrame) > 75 { ws.cancel(with: .goingAway, reason: nil); return }
       try await ws.send(.string("ping"))
      } catch { return }
     }
    }
    do {
     // The documented stream is main-only. REST remains authoritative for Chinese text and IDs.
     try await ws.send(.string("ping"))
     while !Task.isCancelled {
      let message = try await ws.receive()
      self.lastFrame = Date(); if !self.wsConnected { self.wsConnected = true }; retry = 1
      let data: Data
      switch message { case .string(let s): data = Data(s.utf8); case .data(let d): data = d; @unknown default: continue }
      if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any], obj["news_title"] != nil, self.selected.contains("main") { self.due["main"] = .distantPast }
     }
    } catch { if self.wsConnected { self.wsConnected = false } }
    self.heartbeat?.cancel(); ws.cancel(with: .goingAway, reason: nil)
    if Task.isCancelled { return }
    try? await Task.sleep(nanoseconds: UInt64(retry * 1_000_000_000)); retry = min(60, retry * 2)
   }
  }
 }
 func refreshPermission() {
  UNUserNotificationCenter.current().getNotificationSettings { settings in
   Task { @MainActor in
    switch settings.authorizationStatus { case .authorized, .provisional: self.notificationStatus = "已允许"; case .denied: self.notificationStatus = "系统未允许通知"; default: self.notificationStatus = "尚未允许通知" }
   }
  }
 }
 func requestPermission() {
  UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, error in
   Task { @MainActor in self.refreshPermission(); if let error { self.errorText = error.localizedDescription } }
  }
 }
 func testNotification() {
  requestPermission()
  Task {
   try? await Task.sleep(nanoseconds: 1_000_000_000)
   let content = UNMutableNotificationContent(); content.title = "方程式快讯 · 测试通知"; content.body = "通知已接入。可在卡片设置中独立控制横幅和提示音。"
   if sound && policy.playSound(at: Date()) { content.sound = .default }
   do { try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "test-\(UUID())", content: content, trigger: nil)) }
   catch { errorText = error.localizedDescription }
  }
 }
 private func notify(_ news: [News]) {
  guard !news.isEmpty, !paused else { return }
  if policy.playSound(at: Date()) { NSSound(named: "Glass")?.play() }
  guard policy.showBanner else { return }
  let content = UNMutableNotificationContent()
  if news.count == 1, let n = news.first {
   content.title = "快讯 · \(n.isImportant ? "【重要】" : "")\(n.source ?? Channel.name(n.channels.first ?? "main"))"
   content.body = n.title; content.userInfo = ["url": n.url]
  } else {
   content.title = "快讯 · \(news.count) 条新消息"
   content.body = news.suffix(3).reversed().map(\.title).joined(separator: "\n")
   if let n = news.last { content.userInfo = ["url": n.url] }
  }
  UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "news-\(news.last!.id)", content: content, trigger: nil)) { error in
   if let error { Task { @MainActor in self.errorText = "通知发送失败：\(error.localizedDescription)" } }
  }
 }
 nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) { completionHandler([.banner, .list, .sound]) }
 nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
  if let s = response.notification.request.content.userInfo["url"] as? String, let u = URL(string: s), u.scheme == "https" { Task { @MainActor in NSWorkspace.shared.open(u) } }
  completionHandler()
 }
}
