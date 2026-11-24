# 方程式快讯 · macOS 桌面卡片

一个使用方程式新闻公开接口的 macOS 原生桌面快讯应用，支持多频道订阅、后台监控和系统通知。无需 API Key。

- 默认订阅方程式新闻（main）。卡片右上角滑杆按钮可多选 15 个频道。
- 通知横幅默认开启、提示音默认关闭。可分别开关，或静音 30 分钟、暂停全部提醒。
- 关闭卡片不退出：菜单栏波形图标 → 显示快讯卡片 / 退出。
- 卡片可拖动缩放，可开启置顶；窗口不透明度可调 45%–100%，实时生效并保存。
- 各频道使用固定彩色标签，时间采用较大的等宽字体，统一显示北京时间。
- 位置、频道、筛选与提醒设置保存在本机。
- 币种用逗号分隔，关键词与币种同时作用于显示及提醒。空白表示不过滤。
- 点击标题打开原文；AI 解读来自接口，标明 AI 生成，仅供参考。
- 首次启动/新订阅静默载入历史，不通知历史条目。重连补齐新消息，同编号跨频道去重，批量消息合并通知。

## 网络与限制
主频道使用 WebSocket 触发 REST 更新（从 REST 获取中文及编号），30 秒文本心跳、指数退避重连；其它频道 REST 约 15–30 秒一轮。请求间隔至少 1.1 秒，支持 ETag、429 退避。历史补齐每轮至多 3 页，保留游标后续继续，避免一个频道长期占用连接。断网后保留现有内容并显示错误。

电脑睡眠、应用退出期间不能实时接收。重启会静默重新建立基线；当前版本不启用开机自启动、不持久化快讯历史。窗口是原生应用卡片，不是 WidgetKit 系统小组件。通知横幅受系统通知权限、专注模式及屏幕共享设置影响。提示音使用本地声音，与通知横幅开关独立。

## 构建与测试
需要 Apple Silicon Mac 和 Xcode Command Line Tools；最低 macOS 13，无第三方依赖。

```sh
git clone https://github.com/Qian-Peng/quation_news.git
cd quation_news
./build.sh
swiftc -module-cache-path /tmp/eqn-module-cache Sources/Core.swift Tests/CoreTests.swift -o /tmp/eqn-core-tests
/tmp/eqn-core-tests
```

构建产物 `build/EquationNews.app` 使用本机临时签名，供此 Mac 使用，不是经 Apple 公证的分发版。

## 安装与启动

```sh
mkdir -p ~/Applications
ditto build/EquationNews.app ~/Applications/EquationNews.app
open ~/Applications/EquationNews.app
```

首次启动允许系统通知。可在 Finder 中为应用创建替身并移至桌面。更新前从菜单栏退出应用，再重新构建、复制和启动。

公开接口：https://eqn.news/api-docs
