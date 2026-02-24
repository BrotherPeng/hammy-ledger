import WebSocket from 'ws';
import { config } from '../lib/config.js';
import { logger } from '../utils/logger.js';

/**
 * 实时语音识别服务
 * 使用阿里云 DashScope WebSocket API 实现实时语音转文字
 * 
 * 注意：本服务仅负责 ASR 逻辑，不处理 Socket.IO
 * Socket.IO 相关逻辑由 socketService.js 负责
 */
class AsrService {
  constructor() {
    this.sessions = new Map();
  }

  /**
   * 创建实时语音识别会话
   * @param {string} sessionId - 会话 ID
   * @param {object} callbacks - 回调函数
   * @param {function} callbacks.onResult - 识别结果回调 ({ text, isFinal })
   * @param {function} callbacks.onError - 错误回调
   * @param {function} callbacks.onSpeechStarted - 语音开始回调
   * @param {function} callbacks.onSpeechStopped - 语音结束回调
   * @returns {Promise<void>}
   */
  async createSession(sessionId, callbacks = {}) {
    // 如果会话已存在，先关闭
    if (this.sessions.has(sessionId)) {
      await this.closeSession(sessionId);
    }

    const session = new AsrSession({
      sessionId,
      apiKey: config.dashScope.apiKey,
      asrConfig: config.dashScope.asr,
      language: callbacks.language || 'zh',
      onResult: callbacks.onResult,
      onError: callbacks.onError,
      onSpeechStarted: callbacks.onSpeechStarted,
      onSpeechStopped: callbacks.onSpeechStopped,
    });

    this.sessions.set(sessionId, session);
    await session.connect();
    
    logger.info(`[ASR] Session ${sessionId} created`);
  }

  /**
   * 发送音频数据
   * @param {string} sessionId - 会话 ID
   * @param {Buffer|ArrayBuffer|Uint8Array} audioData - 音频数据
   */
  sendAudio(sessionId, audioData) {
    const session = this.sessions.get(sessionId);
    if (!session) {
      logger.warn(`[ASR] Session ${sessionId} not found`);
      return;
    }
    session.sendAudio(audioData);
  }

  /**
   * 发送 Base64 编码的音频数据
   * @param {string} sessionId - 会话 ID
   * @param {string} audioBase64 - Base64 编码的音频数据
   */
  sendAudioFromBase64(sessionId, audioBase64) {
    const audioBuffer = Buffer.from(audioBase64, 'base64');
    this.sendAudio(sessionId, audioBuffer);
  }

  /**
   * 关闭会话
   * @param {string} sessionId - 会话 ID
   */
  async closeSession(sessionId) {
    const session = this.sessions.get(sessionId);
    if (session) {
      await session.close();
      this.sessions.delete(sessionId);
      logger.info(`[ASR] Session ${sessionId} closed`);
    }
  }

  /**
   * 获取会话状态
   * @param {string} sessionId - 会话 ID
   * @returns {boolean}
   */
  hasSession(sessionId) {
    return this.sessions.has(sessionId);
  }

  /**
   * 获取所有会话
   * @returns {Map<string, AsrSession>}
   */
  getSessions() {
    return this.sessions;
  }
}

/**
 * 单个 ASR 会话
 */
class AsrSession {
  constructor(options) {
    this.sessionId = options.sessionId;
    this.apiKey = options.apiKey;
    this.asrConfig = options.asrConfig;
    this.language = options.language;
    this.onResult = options.onResult;
    this.onError = options.onError;
    this.onSpeechStarted = options.onSpeechStarted;
    this.onSpeechStopped = options.onSpeechStopped;

    this.ws = null;
    this.isClosed = false;
    this.isSessionReady = false;
    this.eventCounter = 0;
    this.accumulatedText = '';
  }

  _generateEventId() {
    return `event_${this.sessionId}_${++this.eventCounter}_${Date.now()}`;
  }

  async connect() {
    return new Promise((resolve, reject) => {
      try {
        const url = `${this.asrConfig.baseUrl}?model=${encodeURIComponent(this.asrConfig.model)}`;

        logger.info(`[ASR] Creating session ${this.sessionId}, connecting to ${url}`);

        this.ws = new WebSocket(url, {
          headers: {
            Authorization: `Bearer ${this.apiKey}`,
            'OpenAI-Beta': 'realtime=v1',
          },
        });

        this.ws.on('open', () => {
          logger.info(`[ASR] Session ${this.sessionId} WebSocket connected`);
          this._sendSessionUpdate();
          resolve();
        });

        this.ws.on('message', (data) => {
          this._handleMessage(data);
        });

        this.ws.on('error', (err) => {
          logger.error(`[ASR] Session ${this.sessionId} WebSocket error`, err);
          if (this.onError) {
            this.onError(err);
          }
          reject(err);
        });

        this.ws.on('close', (code, reason) => {
          logger.info(`[ASR] Session ${this.sessionId} closed: code=${code}, reason=${reason}`);
          this.isClosed = true;
        });
      } catch (error) {
        logger.error(`[ASR] Session ${this.sessionId} connection failed`, error);
        if (this.onError) {
          this.onError(error);
        }
        reject(error);
      }
    });
  }

  _sendSessionUpdate() {
    const sessionConfig = {
      event_id: this._generateEventId(),
      type: 'session.update',
      session: {
        modalities: ['text'],
        input_audio_format: 'pcm',
        sample_rate: this.asrConfig.sampleRate,
        input_audio_transcription: {
          language: this.language,
        },
        turn_detection: this.asrConfig.enableServerVad
          ? {
              type: 'server_vad',
              threshold: 0.2,
              silence_duration_ms: 800,
            }
          : null,
      },
    };

    logger.info(`[ASR] Session ${this.sessionId} sending session.update`);
    this.ws.send(JSON.stringify(sessionConfig));
    this.isSessionReady = true;
  }

  _handleMessage(rawData) {
    let payload = null;
    try {
      const text = rawData.toString('utf8');
      payload = JSON.parse(text);
    } catch {
      logger.debug(`[ASR] Session ${this.sessionId} received non-JSON message`);
      return;
    }

    const eventType = payload.type || '';

    switch (eventType) {
      case 'session.created':
        logger.info(`[ASR] Session ${this.sessionId} created`);
        break;

      case 'session.updated':
        logger.info(`[ASR] Session ${this.sessionId} updated`);
        break;

      case 'input_audio_buffer.speech_started':
        logger.debug(`[ASR] Session ${this.sessionId} speech started`);
        if (this.onSpeechStarted) {
          this.onSpeechStarted({ sessionId: this.sessionId });
        }
        break;

      case 'input_audio_buffer.speech_stopped':
        logger.info(`[ASR] Session ${this.sessionId} speech stopped`);
        if (this.onSpeechStopped) {
          this.onSpeechStopped({ sessionId: this.sessionId });
        }
        break;

      case 'conversation.item.input_audio_transcription.text':
        // 实时识别文本
        const fixedText = payload.text || '';
        const stashText = payload.stash || '';
        const fullText = fixedText + stashText;

        if (fullText) {
          logger.info(`[ASR] Session ${this.sessionId} transcription: ${fullText}`);
          this.accumulatedText = fullText;
          if (this.onResult) {
            this.onResult({
              text: fullText,
              isFinal: false,
            });
          }
        }
        break;

      case 'conversation.item.input_audio_transcription.completed':
        // 识别完成
        const transcript = payload.transcript || this.accumulatedText;
        logger.info(`[ASR] Session ${this.sessionId} completed: ${transcript}`);
        if (this.onResult && transcript) {
          this.onResult({
            text: transcript,
            isFinal: true,
          });
        }
        this.accumulatedText = '';
        break;

      case 'error':
        logger.error(`[ASR] Session ${this.sessionId} error:`, payload);
        if (this.onError) {
          this.onError(new Error(payload.error?.message || 'ASR error'));
        }
        break;

      default:
        logger.debug(`[ASR] Session ${this.sessionId} unhandled event: ${eventType}`);
    }
  }

  sendAudio(audioData) {
    if (!this.ws || this.isClosed) {
      logger.warn(`[ASR] Session ${this.sessionId} is closed or not connected`);
      return;
    }

    if (!this.isSessionReady) {
      logger.warn(`[ASR] Session ${this.sessionId} is not ready`);
      return;
    }

    try {
      const buffer = Buffer.isBuffer(audioData) ? audioData : Buffer.from(audioData);
      const base64Audio = buffer.toString('base64');

      const appendEvent = {
        event_id: this._generateEventId(),
        type: 'input_audio_buffer.append',
        audio: base64Audio,
      };

      this.ws.send(JSON.stringify(appendEvent));
    } catch (error) {
      logger.error(`[ASR] Session ${this.sessionId} failed to send audio`, error);
    }
  }

  async close(reason = 'normal') {
    if (this.isClosed) return;

    try {
      logger.info(`[ASR] Closing session ${this.sessionId}, reason: ${reason}`);
      this.isClosed = true;

      if (this.ws && this.ws.readyState === WebSocket.OPEN) {
        this.ws.close(1000, reason);
      }
    } catch (error) {
      logger.error(`[ASR] Failed to close session ${this.sessionId}`, error);
    }
  }
}

// 导出单例
export const asrService = new AsrService();
