import express from 'express';
import { dashScopeService } from '../services/dashScopeService.js';
import { AGENT_SYSTEM_PROMPT } from '../services/agentPrompt.js';
import { logger } from '../utils/logger.js';

const router = express.Router();

/**
 * POST /v1/chat/stream
 * 单轨流式大模型调用：App只管发消息和 SQL执行反馈，Server只管转发给大模型
 */
router.post('/stream', async (req, res) => {
  try {
    const { messages, model } = req.body;

    // 获取最后一条用户消息
    const userMessage = messages
      ?.filter(m => m.role === 'user')
      ?.pop()
      ?.content;

    if (!userMessage) {
      return res.status(400).json({ error: 'No user message found' });
    }

    logger.info(`💬 Stream chat received: ${userMessage.substring(0, 50)}...`);
    logger.debug(
      `[Server] 接收到了来自 App 端下发的全量上下文消息组 (JSON): \n${JSON.stringify(messages, null, 2)}`
    );

    // 设置响应头以支持 SSE (Server-Sent Events)
    res.setHeader('Content-Type', 'text/event-stream; charset=utf-8');
    res.setHeader('Cache-Control', 'no-cache');
    res.setHeader('Connection', 'keep-alive');
    // 如果存在跨域需求，视情况放开：
    // res.setHeader('Access-Control-Allow-Origin', '*');

    // 把所有的请求发给 Aliyun 并且绑定流式 Chunk 处理
    const options = {
      model: model || null, // default is picked up by DashScopeService
    };

    // 增加累加器，用于记录从大模型获取到的全量字符串
    let fullResponse = '';

    // 这里有个小技巧，如果是 SQL_RESULT 回传，说明是在上文语境里，继续塞给 LLM
    // 之前可能有一些旧格式的代码块，不用担心，LLM 的上下文窗口能够消化。
    await dashScopeService.createStreamingChatCompletion(
      messages, 
      AGENT_SYSTEM_PROMPT, 
      (chunkText) => {
        fullResponse += chunkText;
        // SSE 规范：以 data: 开头，包裹 JSON 数据
        res.write(`data: ${JSON.stringify({ text: chunkText })}\n\n`);
      }, 
      options
    );

    // 传输结束，发一个特殊的结尾事件
    res.write('event: done\ndata: [DONE]\n\n');
    res.end();
    logger.info(`✅ Streaming finished for user message.`);
    // 完整打印大模型侧生成的 Markdown 与代码区块
    logger.debug(`\n========== 🤖 AI 回复完整内容 ==========\n${fullResponse}\n========================================\n`);

  } catch (error) {
    logger.error('❌ Stream chat error:', error);
    if (!res.headersSent) {
      res.status(500).json({
        error: 'Streaming failed',
        message: error.message
      });
    } else {
      // 通过 text 下发错误，让前段直观渲染报错提醒，并严谨地用 [DONE] 终结心跳
      res.write(`data: ${JSON.stringify({ text: `\n\n**[网络断连或限流]**: ${error.message}` })}\n\n`);
      res.write('event: done\ndata: [DONE]\n\n');
      res.end();
    }
  }
});

/**
 * 为了兼容老的调用如果不希望使用 Stream，也可以留着这个普通的 completions
 */
router.post('/completions', async (req, res) => {
  try {
    const { messages, model } = req.body;
    logger.info(`💬 Normal chat received`);

    const reply = await dashScopeService.createChatCompletion(
      messages,
      AGENT_SYSTEM_PROMPT,
      { model: model || null }
    );

    res.json({
      choices: [{
        message: {
          role: 'assistant',
          content: reply
        }
      }]
    });
  } catch (error) {
    logger.error('❌ Chat route error:', error);
    res.status(500).json({ error: error.message });
  }
});

export default router;
