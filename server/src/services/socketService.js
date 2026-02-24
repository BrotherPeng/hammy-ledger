import { Server } from 'socket.io';
import { asrService } from './asrService.js';
import { logger } from '../utils/logger.js';

/**
 * Socket.IO 服务
 * 处理客户端连接和事件
 */
class SocketService {
  constructor() {
    this.io = null;
  }

  /**
   * 初始化 Socket.IO
   * @param {Server} io - Socket.IO 实例
   */
  init(io) {
    this.io = io;

    io.on('connection', (socket) => {
      logger.info(`[Socket] Client connected: ${socket.id}`);

      // ============ ASR 相关事件 ============

      // 开始语音识别
      socket.on('asr:start', async (data) => {
        const { sessionId, language } = data;
        
        if (!sessionId) {
          socket.emit('asr:error', { sessionId, error: 'sessionId is required' });
          return;
        }

        logger.info(`[Socket] asr:start - sessionId: ${sessionId}, language: ${language}`);

        try {
          await asrService.createSession(sessionId, {
            language: language || 'zh',
            onResult: (result) => {
              // 推送识别结果
              socket.emit('asr:result', {
                sessionId,
                ...result
              });
            },
            onError: (error) => {
              logger.error(`[ASR] Session ${sessionId} error:`, error);
              socket.emit('asr:error', {
                sessionId,
                error: error.message
              });
            },
            onSpeechStarted: () => {
              socket.emit('asr:speech_started', { sessionId });
            },
            onSpeechStopped: () => {
              socket.emit('asr:speech_stopped', { sessionId });
            },
          });

          socket.emit('asr:started', { sessionId });
        } catch (error) {
          logger.error(`[Socket] asr:start error:`, error);
          socket.emit('asr:error', {
            sessionId,
            error: error.message
          });
        }
      });

      // 发送音频数据
      socket.on('asr:audio', (data) => {
        const { sessionId, audio } = data;

        if (!sessionId || !audio) {
          socket.emit('asr:error', { sessionId, error: 'sessionId and audio are required' });
          return;
        }

        // 转发给 ASR 服务
        asrService.sendAudioFromBase64(sessionId, audio);
      });

      // 停止语音识别
      socket.on('asr:stop', async (data) => {
        const { sessionId } = data;

        if (!sessionId) {
          socket.emit('asr:error', { sessionId, error: 'sessionId is required' });
          return;
        }

        logger.info(`[Socket] asr:stop - sessionId: ${sessionId}`);

        try {
          await asrService.closeSession(sessionId);
          socket.emit('asr:stopped', { sessionId });
        } catch (error) {
          logger.error(`[Socket] asr:stop error:`, error);
          socket.emit('asr:error', {
            sessionId,
            error: error.message
          });
        }
      });

      // ============ 其他事件 ============

      // 客户端断开连接
      socket.on('disconnect', () => {
        logger.info(`[Socket] Client disconnected: ${socket.id}`);
        // 可以在这里清理资源
      });

      // 心跳
      socket.on('ping', () => {
        socket.emit('pong', { timestamp: Date.now() });
      });
    });
  }

  /**
   * 获取 Socket.IO 实例
   * @returns {Server}
   */
  getIO() {
    return this.io;
  }

  /**
   * 广播消息
   * @param {string} event - 事件名
   * @param {any} data - 数据
   */
  broadcast(event, data) {
    if (this.io) {
      this.io.emit(event, data);
    }
  }
}

// 导出单例
export const socketService = new SocketService();
