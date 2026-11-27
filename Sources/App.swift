import AppKit
import SwiftUI

private let accent = Color(red: 0.19, green: 0.84, blue: 0.70)

private func channelColor(_ key: String) -> Color {
 let palette: [String: UInt32] = [
  "main": 0x30D6B3, "tradfi": 0x7DAEFF, "binance": 0xF5CD55,
  "korea": 0xC4A0FF, "tier2": 0xFFAC70, "tier3": 0xDAA87B,
  "alpha": 0xE4EC87, "hl": 0x8AE6CD, "earn": 0xA4D577,
  "pricechange": 0xFF8193, "major": 0xFF6262, "tfmoves": 0xFFAAAD,
  "blockbeats": 0x6EB5FF, "blockbeats_important": 0xFFB45C,
  "oi": 0x75D6EE, "cz": 0xE9B0E7, "elon": 0xB2BBD5
 ]
 let rgb = palette[key] ?? 0xAEB8C8
 return Color(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
}

struct CardView: View {
 @ObservedObject var model: Monitor
 @State private var showSettings = false
 @State private var blockBeatsKeyInput = ""
 var body: some View {
  VStack(spacing: 0) {
   header
   HStack(spacing: 7) {
    Circle().fill(model.errorText.isEmpty ? accent : .orange).frame(width: 6, height: 6)
    Text(model.connection).lineLimit(1)
    Spacer()
    Text("\(model.selected.count) 个频道").foregroundStyle(.secondary)
   }.font(.system(size: 10, weight: .medium)).padding(.horizontal, 20).padding(.bottom, 12)
   Divider().opacity(0.4)
   if !model.errorText.isEmpty {
    Text(model.errorText).font(.caption).foregroundStyle(.orange).lineLimit(3).frame(maxWidth: .infinity, alignment: .leading).padding(12).background(Color.orange.opacity(0.07))
   }
   if model.paused {
    Label("提醒已暂停，快讯仍在更新", systemImage: "bell.slash.fill").font(.caption).foregroundStyle(.orange).padding(8)
   }
   if model.visibleItems.isEmpty {
    Spacer()
    VStack(spacing: 12) {
     Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 32)).foregroundStyle(accent)
     Text(model.selected.isEmpty ? "选择你关心的频道" : "等待快讯").font(.headline)
     Text(model.selected.isEmpty ? "点击右上角设置，开始订阅" : "首次加载历史消息不会发送提醒\n可在设置中调整币种与关键词筛选")
      .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
    }.padding()
    Spacer()
   } else {
    NewsList(items: model.visibleItems, selected: model.selected).equatable()
   }
   Divider().opacity(0.4)
   footer
  }
  .background(Color(nsColor: .windowBackgroundColor))
  .preferredColorScheme(.dark)
  .frame(minWidth: 360, minHeight: 380)
  .sheet(isPresented: $showSettings) { settings }
 }
 private var header: some View {
  HStack(spacing: 10) {
   ZStack {
    RoundedRectangle(cornerRadius: 12).fill(accent.opacity(0.14)).frame(width: 38, height: 38)
    Image(systemName: "waveform.path").font(.system(size: 20, weight: .semibold)).foregroundStyle(accent)
   }
   VStack(alignment: .leading, spacing: 3) {
    Text("方程式快讯").font(.system(size: 17, weight: .bold))
    Text("E Q U A T I O N  N E W S").font(.system(size: 8, weight: .medium)).foregroundStyle(.secondary)
   }
   Spacer(minLength: 4)
   Button { model.paused.toggle() } label: { Image(systemName: model.paused ? "bell.slash" : "bell") }.help(model.paused ? "恢复提醒" : "暂停所有提醒").accessibilityLabel("暂停或恢复提醒")
   Button { showSettings = true; model.refreshPermission() } label: { Image(systemName: "slider.horizontal.3") }.help("订阅与提醒设置").accessibilityLabel("订阅与提醒设置")
  }.buttonStyle(.borderless).padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 14)
 }
 private var footer: some View {
  HStack(spacing: 9) {
   Button { model.sound.toggle() } label: { Image(systemName: model.sound ? "speaker.wave.2" : "speaker.slash") }.help(model.sound ? "关闭提示音" : "开启提示音").accessibilityLabel("提示音开关")
   if model.mutedUntil > Date() { Text("暂时静音").foregroundStyle(.orange) }
   else { Text("北京时间").foregroundStyle(.secondary) }
   Spacer()
   if let sync = model.lastSync { Text("更新 " + NewsTime.format(sync).suffix(8)).font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1) }
   Button { model.refresh() } label: { Image(systemName: "arrow.clockwise") }.help("刷新快讯").accessibilityLabel("刷新快讯")
  }.font(.system(size: 10)).buttonStyle(.borderless).padding(.horizontal, 20).padding(.vertical, 12)
 }
 private var settings: some View {
  VStack(alignment: .leading, spacing: 16) {
   HStack { Text("订阅与提醒").font(.title2.bold()); Spacer(); Button("完成") { showSettings = false }.keyboardShortcut(.defaultAction) }
   ScrollView {
    VStack(alignment: .leading, spacing: 18) {
     GroupBox {
      VStack(alignment: .leading, spacing: 10) {
       HStack {
        Text("窗口不透明度")
        Spacer()
        Text("\(Int((model.windowOpacity * 100).rounded()))%").monospacedDigit()
        Button("恢复默认") { model.windowOpacity = 1 }
       }
       Slider(value: $model.windowOpacity, in: 0.45...1, step: 0.05)
        .accessibilityLabel("窗口不透明度")
       Text("向左更透明，向右更清晰；文字和窗口一起调整，自动保存。")
        .font(.caption2).foregroundStyle(.secondary)
      }.padding(8)
     } label: { Text("窗口外观") }
     GroupBox {
      VStack(alignment: .leading, spacing: 10) {
       Toggle("通知横幅", isOn: $model.banners)
       Toggle("提示音", isOn: $model.sound)
       Toggle("暂停全部提醒（继续更新快讯）", isOn: $model.paused)
       HStack {
        Button("静音 30 分钟") { model.mutedUntil = Date().addingTimeInterval(1800) }
        Button("恢复提示音") { model.mutedUntil = .distantPast; model.sound = true }
       }
       Text("通知权限：\(model.notificationStatus)").font(.caption).foregroundStyle(.secondary)
       HStack {
        Button("允许通知") { model.requestPermission() }
        Button("测试通知") { model.testNotification() }
        Button("系统设置") { if let u = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") { NSWorkspace.shared.open(u) } }
       }
       Text("系统专注模式或通知设置可能隐藏横幅。测试通知用于验证权限。")
        .font(.caption2).foregroundStyle(.secondary)
      }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
     } label: { Text("消息提示") }
     GroupBox {
      LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 12) {
       ForEach(Channel.all) { channel in
        Toggle(isOn: Binding(get: { model.selected.contains(channel.id) }, set: { _ in model.toggleChannel(channel.id) })) {
         HStack(spacing: 5) {
          Circle().fill(channelColor(channel.id)).frame(width: 7, height: 7)
          Text(channel.name).foregroundStyle(channelColor(channel.id))
         }
        }.font(.system(size: 12))
       }
      }.padding(8)
      Text("主频道：实时连接 + REST 补齐。方程式其他频道：约 15–30 秒轮询。BlockBeats 按下方设置更新。新订阅先静默载入历史。")
       .font(.caption2).foregroundStyle(.secondary).padding(8)
     } label: { Text("订阅频道 · \(model.selected.count)") }
     GroupBox {
      VStack(alignment: .leading, spacing: 10) {
       Text(model.blockBeatsKeyStatus).font(.caption).foregroundStyle(.secondary)
       Button("重新读取钥匙串") { model.reloadBlockBeatsKey() }
       SecureField("输入新的 BlockBeats API Key", text: $blockBeatsKeyInput).textFieldStyle(.roundedBorder)
       Button("保存到钥匙串") { model.saveBlockBeatsKey(blockBeatsKeyInput); blockBeatsKeyInput = "" }.disabled(blockBeatsKeyInput.isEmpty)
       Picker("更新间隔", selection: $model.blockBeatsInterval) {
        Text("1 分钟").tag(60.0); Text("3 分钟").tag(180.0); Text("5 分钟").tag(300.0)
        Text("15 分钟").tag(900.0); Text("30 分钟").tag(1800.0)
       }
       Text("额度取决于你的套餐。两个订阅分别请求；默认 5 分钟更新。重要标记来自官方重要快讯分类。")
        .font(.caption2).foregroundStyle(.secondary)
      }.padding(8)
     } label: { Text("BlockBeats 接入") }

     GroupBox {
      VStack(alignment: .leading, spacing: 10) {
       TextField("币种，例如 BTC, ETH（留空为全部）", text: $model.coinFilter)
       TextField("关键词（留空为全部）", text: $model.keyword)
       Text("筛选同时作用于卡片和提醒；币种之间为“或”，与关键词为“且”。BlockBeats 没有币种标签，按标题和正文中的完整代码匹配。").font(.caption2).foregroundStyle(.secondary)
      }.textFieldStyle(.roundedBorder).padding(8)
     } label: { Text("关注内容") }
     Toggle("卡片置于其他窗口上方", isOn: $model.floating)
     Text("关闭卡片后，菜单栏仍会监控。电脑休眠或断网时无法接收实时消息；重连后自动补齐。退出请使用菜单栏菜单。")
      .font(.caption).foregroundStyle(.secondary)
    }
   }
  }.padding(22).frame(width: 470, height: 650).preferredColorScheme(.dark)
 }
}

// Status/footer changes do not invalidate the scrolling subtree.
private struct NewsList: View, Equatable {
 let items: [News]
 let selected: Set<String>
 @State private var expanded: String?
 static func == (lhs: Self, rhs: Self) -> Bool { lhs.items == rhs.items && lhs.selected == rhs.selected }
 var body: some View {
  ScrollView {
   LazyVStack(spacing: 0) {
    ForEach(items) { news in
     VStack(spacing: 0) {
      newsRow(news)
      Divider().opacity(0.25).padding(.horizontal, 20)
     }
    }
   }
  }
 }
 private func newsRow(_ news: News) -> some View {
  let channel = news.isImportant && selected.contains("blockbeats_important") ? "blockbeats_important" : (news.channels.first(where: selected.contains) ?? "main")
  let tagChannels = news.provider == "blockbeats" ? news.channels.sorted() : [channel]
  return VStack(alignment: .leading, spacing: 9) {
   HStack(spacing: 6) {
    ForEach(tagChannels, id: \.self) { key in
     let tint = channelColor(key)
     Text(key == "blockbeats_important" && tagChannels.count > 1 ? "重要" : Channel.name(key))
      .font(.system(size: 11, weight: .semibold)).foregroundStyle(tint)
      .padding(.horizontal, 7).padding(.vertical, 4)
      .background(tint.opacity(0.12), in: Capsule()).lineLimit(1)
      .help(Channel.name(key))
    }
    Spacer()
    Text(news.displayTime).font(.system(size: 13, weight: .medium, design: .monospaced)).foregroundStyle(.secondary).fixedSize()
   }
   Button { if let url = news.safeURL { NSWorkspace.shared.open(url) } } label: {
    Text(news.title).font(.system(size: 14, weight: .medium)).lineSpacing(5).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(.primary)
   }.buttonStyle(.plain).help("打开原文")
   HStack(spacing: 5) {
    ForEach(Array((news.coins ?? []).prefix(5)), id: \.self) { coin in
     Text(coin).font(.system(size: 9, weight: .semibold)).padding(.horizontal, 6).padding(.vertical, 3).background(accent.opacity(0.1), in: Capsule()).foregroundStyle(accent)
    }
    Text(news.source ?? "").font(.system(size: 10)).foregroundStyle(.tertiary).lineLimit(1)
    Spacer()
    if news.body?.isEmpty == false {
     Button(expanded == news.id ? "收起" : "全文") { expanded = expanded == news.id ? nil : news.id }.font(.system(size: 10)).buttonStyle(.borderless)
    }
    if news.ai != nil {
     Button(expanded == news.id ? "收起" : "AI 解读") { expanded = expanded == news.id ? nil : news.id }.font(.system(size: 10)).buttonStyle(.borderless)
    }
    Image(systemName: "arrow.up.right").font(.system(size: 9)).foregroundStyle(.tertiary)
   }
   if expanded == news.id, let body = news.body {
    Text(body).font(.system(size: 13)).lineSpacing(4).textSelection(.enabled)
     .padding(10).frame(maxWidth: .infinity, alignment: .leading).background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
   }
   if expanded == news.id, let ai = news.ai {
    VStack(alignment: .leading, spacing: 7) {
     ForEach(Array((ai.summary?.points ?? []).enumerated()), id: \.offset) { _, p in Text("• " + (p.zh ?? p.en ?? "")) }
     ForEach(Array((ai.overview?.zh?.paragraphs ?? []).enumerated()), id: \.offset) { _, p in Text(p.text) }
     if ai.overview?.status == "pending" { Text("AI 正在检索，请稍后刷新。") }
     Text("AI 生成，仅供参考").foregroundStyle(.orange)
    }.font(.caption).lineSpacing(3).padding(10).background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
   }
  }.padding(.horizontal, 20).padding(.vertical, 15)
 }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
 let monitor = Monitor()
 var window: NSWindow!
 var statusItem: NSStatusItem!
 func applicationDidFinishLaunching(_ notification: Notification) {
  NSApp.setActivationPolicy(.accessory)
  let root = CardView(model: monitor)
  window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 430, height: 650), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
  window.title = "方程式快讯"; window.titleVisibility = .hidden; window.titlebarAppearsTransparent = true
  window.isMovableByWindowBackground = true; window.minSize = NSSize(width: 360, height: 420)
  window.isReleasedWhenClosed = false; window.delegate = self
  window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
  window.contentView = NSHostingView(rootView: root)
  window.setFrameAutosaveName("EquationNewsCard")
  if !window.setFrameUsingName("EquationNewsCard"), let screen = NSScreen.main {
   window.setFrameOrigin(NSPoint(x: screen.visibleFrame.maxX - 458, y: screen.visibleFrame.maxY - 690))
  }
  window.level = monitor.floating ? .floating : .normal
  window.alphaValue = monitor.windowOpacity
  monitor.windowOpacityChanged = { [weak self] value in self?.window.alphaValue = min(1, max(0.45, value)) }
  monitor.windowLevelChanged = { [weak self] value in self?.window.level = value ? .floating : .normal }
  statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  statusItem.button?.image = NSImage(systemSymbolName: "waveform.path", accessibilityDescription: "方程式快讯")
  statusItem.button?.toolTip = "方程式快讯 · 后台监控"
  let menu = NSMenu(); menu.delegate = self; statusItem.menu = menu
  showCard(); monitor.start()
  if !UserDefaults.standard.bool(forKey: "permissionRequested") {
   UserDefaults.standard.set(true, forKey: "permissionRequested"); monitor.requestPermission()
  }
 }
 func menuNeedsUpdate(_ menu: NSMenu) {
  menu.removeAllItems()
  add(menu, "显示快讯卡片", #selector(showCard))
  add(menu, monitor.paused ? "恢复消息提醒" : "暂停消息提醒", #selector(togglePause))
  add(menu, monitor.banners ? "关闭通知横幅" : "开启通知横幅", #selector(toggleBanners))
  add(menu, monitor.sound ? "关闭提示音" : "开启提示音", #selector(toggleSound))
  add(menu, "静音 30 分钟", #selector(mute))
  add(menu, "恢复提示音", #selector(unmute))
  menu.addItem(.separator())
  let label = NSMenuItem(title: monitor.connection, action: nil, keyEquivalent: ""); label.isEnabled = false; menu.addItem(label)
  add(menu, "刷新快讯", #selector(refresh))
  menu.addItem(.separator()); add(menu, "退出方程式快讯", #selector(quit), key: "q")
 }
 private func add(_ menu: NSMenu, _ title: String, _ action: Selector, key: String = "") { let i = NSMenuItem(title: title, action: action, keyEquivalent: key); i.target = self; menu.addItem(i) }
 @objc func showCard() { window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true) }
 @objc func togglePause() { monitor.paused.toggle() }
 @objc func toggleBanners() { monitor.banners.toggle() }
 @objc func toggleSound() { monitor.sound.toggle() }
 @objc func mute() { monitor.mutedUntil = Date().addingTimeInterval(1800) }
 @objc func unmute() { monitor.mutedUntil = .distantPast; monitor.sound = true }
 @objc func refresh() { monitor.refresh() }
 @objc func quit() { monitor.stop(); NSApp.terminate(nil) }
 func windowShouldClose(_ sender: NSWindow) -> Bool { sender.orderOut(nil); return false }
 func applicationWillTerminate(_ notification: Notification) { monitor.stop() }
}
@main struct EquationNewsApp {
 static func main() {
  if CommandLine.arguments.contains("--import-blockbeats-key") {
   guard let key = ProcessInfo.processInfo.environment["BLOCKBEATS_API_KEY"], !key.isEmpty else { print("BLOCKBEATS_API_KEY unavailable"); exit(1) }
   do {
    try KeyStore.save(key)
    let defaults = UserDefaults.standard
    var channels = Set(defaults.stringArray(forKey: "channels") ?? ["main"])
    channels.formUnion(["blockbeats", "blockbeats_important"])
    defaults.set(Array(channels), forKey: "channels")
    print("BlockBeats key saved to Keychain; subscriptions enabled.")
   } catch { print("Keychain import failed"); exit(1) }
   return
  }
  let app = NSApplication.shared
  let delegate = AppDelegate(); app.delegate = delegate
  withExtendedLifetime(delegate) { app.run() }
 }
}
