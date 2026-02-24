# 仓鼠记账 (Hammy Ledger)

> 基于大模型与语音交互的极简记账应用。

本项目由 Node.js 端 (`server/`) 与 Flutter 客户端 (`app/`) 组成。

## 🚀 真机联调运行说明 (局域网直连版)

真机测试需要手机和电脑在**同一 WiFi 局域网**内。

*注意：目前代码库的 IP 已默认配置为 `192.168.5.240`。若您的电脑 IP 发生变化，请全局替换 `chat_sse_client.dart` 与 `asr_socket_client.dart` 中的 `baseUrl` 字段。*

---

### 第 1 步：启动 Node.js 后端

Node 服务承接大模型流式推流（SSE）和实时语音识别（WebSocket）。

在终端执行：

```bash
cd server/
pnpm install   # 首次运行
pnpm run dev
```

成功启动后，控制台将输出 `Server running on port 3000 at 0.0.0.0`。

---

### 第 2 步：运行 Flutter 客户端

#### 📱 方案 A: 运行到 Android 真机
1. 确保手机和电脑在**同一 WiFi**。
2. 手机开启**开发者选项**和 **USB 调试** 模式。
3. 通过 USB 连接电脑，并允许调试。
4. 在新终端执行：

```bash
cd app/
fvm flutter run --dart-define-from-file=.env.development
```

---

#### 🍎 方案 B: 运行到 iPhone 真机

首次安装需通过 Xcode 签名。

1. 确保 iPhone 和 Mac 连在**同一 WiFi**。
2. 通过 USB 连接 iPhone，并选择「信任此终端」。
3. 在终端执行：
```bash
open app/ios/Runner.xcworkspace
```
4. 在 Xcode 中配置：
   - 选中左侧 `Runner` 工程。
   - 在 `Signing & Capabilities` 勾选 `Automatically manage signing`。
   - 在 `Team` 下拉框中选择您的 Apple ID 账号。
   - 修改 `Bundle Identifier` 为唯一的包名（如 `com.yourname.hammyledger.app`）。
5. 在界面上方设备列表中选择目标实体 iPhone。
6. 点击「运行(Run)」。
7. 首次运行可能引发警告，请在手机打开 `设置 -> 通用 -> VPN 与设备管理` 信任相关的开发者证书。

---

### ⚡️ 调试与代码热同步 (Hot Reload)

在终端使用 `fvm flutter run --dart-define-from-file=.env.development` 期间：

- **热重载 (Hot Reload)**：按 `r` 键，立即同步最新的代码更改。
- **热重启 (Hot Restart)**：按 `R` (大写) 键，重新启动应用并拉取最新代码。
- **退出调试**：按 `q` 键结束运行。

---

### 🎨 核心功能体验

App 启动后，长按底端录音键进行语音会话，支持以下类型指令：

- **记账输入**: *"今天下午打出租车去公司花了大概 35 块钱"*
- **修改修正**: *"帮我删掉刚才那笔去公司的打车记录"*
- **数据查询**: *"帮我看看这大半个月交通花了多少钱？"* (支持图表或卡片展示)

---

### 📄 许可证

本项目采用 Apache License 2.0 许可证。更多信息请参见 [LICENSE](./LICENSE) 文件。