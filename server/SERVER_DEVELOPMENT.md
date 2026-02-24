# 服务端开发文档

> 实时更新开发进度

## 📋 开发进度

| 任务 | 状态 | 说明 |
|------|------|------|
| 项目初始化 | ✅ 完成 | package.json, 依赖安装 |
| 目录结构创建 | ✅ 完成 | src/routes, controllers, services 等 |
| 配置文件 | ✅ 完成 | src/lib/config.js |
| 日志工具 | ✅ 完成 | src/utils/logger.js |
| 服务入口 | ✅ 完成 | src/index.js |
| DashScope SDK 封装 | ✅ 完成 | src/services/dashScopeService.js |
| ASR 服务 | ✅ 完成 | src/services/asrService.js（实时语音识别，使用 WebSocket）|
| 智能系统大脑 (Agent) | ✅ 完成 | src/services/agentPrompt.js |
| Streaming 流式路由 | ✅ 完成 | src/routes/chat.js |

## 📁 项目结构

```
server/
├── src/
│   ├── index.js              # 服务入口
│   ├── lib/
│   │   └── config.js        # 配置管理
│   ├── utils/
│   │   └── logger.js        # 日志工具
│   ├── services/
│   │   ├── dashScopeService.js  # 阿里云 SDK 封装
│   │   ├── asrService.js       # 语音转文字
│   │   └── agentPrompt.js      # AI Agent 顶级心智模板
│   ├── routes/
│   │   ├── asr.js            # 语音转文字路由
│   │   └── chat.js          # SSE 流式代理路由
│   └── controllers/         # 控制器（待添加）
├── logs/                    # 日志目录
├── package.json
├── .gitignore
└── .env                     # 环境变量
```

## 🚀 启动方式

```bash
# 安装依赖
pnpm install

# 启动服务（开发模式）
pnpm dev

# 启动服务（生产模式）
pnpm start
```

## 🎤 语音输入流程

### 客户端交互流程

```
1. 用户点击麦克风按钮 → 发起 Socket.IO 连接
2. 客户端 emit('asr:start', { sessionId, language })
3. 服务端创建 ASR 会话，返回 asr:started
4. 客户端开始采集麦克风音频（PCM 16kHz），实时 emit('asr:audio', { sessionId, audio })
5. 服务端接收音频，推送识别结果 asr:result
6. 用户再次点击按钮或静音超时 → 结束语音输入
7. 客户端 emit('asr:stop', { sessionId })
8. 服务端关闭会话
```

### Socket.IO 事件

#### 客户端 → 服务端

| 事件 | 参数 | 说明 |
|------|------|------|
| `asr:start` | `{ sessionId, language? }` | 开始语音识别 |
| `asr:audio` | `{ sessionId, audio }` | 发送音频（Base64 PCM） |
| `asr:stop` | `{ sessionId }` | 停止语音识别 |

#### 服务端 → 客户端

| 事件 | 参数 | 说明 |
|------|------|------|
| `asr:started` | `{ sessionId }` | 会话创建成功 |
| `asr:speech_started` | `{ sessionId }` | 检测到语音开始 |
| `asr:result` | `{ sessionId, text, isFinal }` | 识别结果（实时） |
| `asr:speech_stopped` | `{ sessionId }` | 检测到语音结束 |
| `asr:completed` | `{ sessionId, text }` | 识别完成 |
| `asr:error` | `{ sessionId, error }` | 错误信息 |

### 技术细节

- **音频格式**: PCM 16kHz，单声道，Base64 编码
- **VAD**: 服务端自动检测语音边界（silence_duration_ms: 800ms）
- **多语言**: 支持 `zh`（中文）、`en`（英文）

---

## 📡 API 接口

### 1. 实时语音识别

#### 1.1 创建会话

**POST** `/v1/audio/sessions`

- Content-Type: `application/json`
- 参数:
  - `sessionId`: 会话 ID（客户端生成）

- 响应:
```json
{
  "sessionId": "session_123",
  "status": "connected"
}
```

#### 1.2 发送音频

**POST** `/v1/audio/sessions/:sessionId/audio`

- Content-Type: `application/json`
- 参数:
  - `audio`: PCM 音频数据（Base64 编码）

- 响应:
```json
{
  "sessionId": "session_123",
  "status": "audio sent"
}
```

> 注意：识别结果通过回调函数返回，后续需要通过 WebSocket 或 SSE 推送给客户端

#### 1.3 关闭会话

**DELETE** `/v1/audio/sessions/:sessionId`

- 响应:
```json
{
  "sessionId": "session_123",
  "status": "closed"
}
```

### 2. LLM 对话（采用 SSE 流式代理）

**POST** `/v1/chat/stream`

- Content-Type: `application/json`
- 参数:
```json
{
  "model": "qwen-plus",
  "messages": [
    {
      "role": "user",
      "content": "[Device Context: 本地时间...] 今天吃饭花了50块钱"
    }
  ]
}
```

- 响应 (Server-Sent Events 格式):
```text
data: {"text":"好的，为您生成了账单：\n\n```sql\nINSERT INTO ...\n```"}

data: [DONE]
```

## 🔧 开发说明

### 服务层职责

1. **dashScopeService**: 统一封装阿里云 OpenAI 兼容 API 调用，支持 Stream
2. **asrService**: 语音转文字
3. **agentPrompt**: 构建 Agent 的世界观，包含表结构约束、Markdown渲染样式及防止非法 SQL
4. **chat.js**: 充当底层通道，拦截请求直接交给大模型流式输出

### 待完成事项

- [x] 多轮对话支持
- [x] 本地 SQLite 闭环逻辑
- [ ] 单元测试

## 📝 更新日志

- **2026-02-20**: 初始化项目，创建基础服务层和路由
