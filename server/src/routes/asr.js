import express from 'express';
import { asrService } from '../services/asrService.js';
import { logger } from '../utils/logger.js';

const router = express.Router();

/**
 * POST /v1/audio/sessions
 * 创建实时语音识别会话
 */
router.post('/sessions', async (req, res) => {
  try {
    const { sessionId } = req.body;

    if (!sessionId) {
      return res.status(400).json({
        error: 'sessionId is required'
      });
    }

    logger.info(`📝 Creating ASR session: ${sessionId}`);

    // 创建会话（不等待结果，通过回调推送）
    await asrService.createSession(
      sessionId,
      // onResult - 识别结果回调
      (result) => {
        logger.info(`[ASR] Session ${sessionId} result:`, result);
        // TODO: 通过 WebSocket 或 SSE 推送给客户端
      },
      // onError - 错误回调
      (error) => {
        logger.error(`[ASR] Session ${sessionId} error:`, error);
      }
    );

    res.json({
      sessionId,
      status: 'connected'
    });
  } catch (error) {
    logger.error('❌ ASR session error:', error);
    res.status(500).json({
      error: 'Failed to create ASR session',
      message: error.message
    });
  }
});

/**
 * POST /v1/audio/sessions/:sessionId/audio
 * 发送音频数据
 */
router.post('/sessions/:sessionId/audio', async (req, res) => {
  try {
    const { sessionId } = req.params;
    const { audio } = req.body; // base64 编码的音频数据

    if (!audio) {
      return res.status(400).json({
        error: 'audio data is required'
      });
    }

    // 解码 base64 音频数据
    const audioBuffer = Buffer.from(audio, 'base64');

    // 发送音频数据
    asrService.sendAudio(sessionId, audioBuffer);

    res.json({
      sessionId,
      status: 'audio sent'
    });
  } catch (error) {
    logger.error('❌ ASR audio error:', error);
    res.status(500).json({
      error: 'Failed to send audio',
      message: error.message
    });
  }
});

/**
 * DELETE /v1/audio/sessions/:sessionId
 * 关闭实时语音识别会话
 */
router.delete('/sessions/:sessionId', async (req, res) => {
  try {
    const { sessionId } = req.params;

    logger.info(`📝 Closing ASR session: ${sessionId}`);

    await asrService.closeSession(sessionId);

    res.json({
      sessionId,
      status: 'closed'
    });
  } catch (error) {
    logger.error('❌ ASR close session error:', error);
    res.status(500).json({
      error: 'Failed to close ASR session',
      message: error.message
    });
  }
});

export default router;
