import OpenAI from 'openai';
import { config } from '../lib/config.js';
import { logger } from '../utils/logger.js';

/**
 * 阿里云 DashScope 服务封装
 * 统一提供 LLM 调用入口，兼容 OpenAI API
 */
class DashScopeService {
  constructor() {
    this.openai = null;
    this.isInitialized = false;
  }

  /**
   * 初始化 OpenAI 客户端
   */
  initialize() {
    if (this.isInitialized) {
      logger.info('✅ DashScopeService already initialized');
      return;
    }

    if (!config.dashScope.apiKey) {
      logger.warn('⚠️ DASHSCOPE_API_KEY is not set, LLM service will not work');
      return;
    }

    this.openai = new OpenAI({
      apiKey: config.dashScope.apiKey,
      baseURL: config.dashScope.baseURL,
    });

    this.isInitialized = true;
    logger.info('✅ DashScopeService initialized successfully');
  }

  /**
   * 创建聊天补全（非流式）
   * @param {string} userMessage - 用户消息
   * @param {string} systemPrompt - 系统提示词
   * @param {object} options - 可选参数 (model, temperature, maxTokens)
   * @returns {Promise<string>} - AI 回复内容
   */
  async createChatCompletion(userMessageOrMessages, systemPrompt = '', options = {}) {
    if (!this.openai) {
      throw new Error('DashScopeService not initialized');
    }

    let messages = [];
    if (systemPrompt) {
      messages.push({ role: 'system', content: systemPrompt });
    }

    if (Array.isArray(userMessageOrMessages)) {
      // Handle multi-turn messages array
      messages.push(...userMessageOrMessages);
    } else {
      // Handle single user message string
      messages.push({ role: 'user', content: userMessageOrMessages });
    }

    try {
      const response = await this.openai.chat.completions.create({
        model: options.model || config.dashScope.model,
        messages,
        temperature: options.temperature || 0.7,
        max_tokens: options.maxTokens || 2000,
      });

      return response.choices[0].message.content;
    } catch (error) {
      logger.error('❌ DashScopeService chat completion error:', error);
      throw error;
    }
  }

  /**
   * 创建聊天补全（流式）
   * @param {Array|string} userMessageOrMessages - 会话历史数组或单个用户消息
   * @param {string} systemPrompt - 系统提示词
   * @param {function} onChunk - 流式输出回调
   * @param {object} options - 可选参数
   */
  async createStreamingChatCompletion(userMessageOrMessages, systemPrompt, onChunk, options = {}) {
    if (!this.openai) {
      throw new Error('DashScopeService not initialized');
    }

    let messages = [];
    if (systemPrompt) {
      messages.push({ role: 'system', content: systemPrompt });
    }

    if (Array.isArray(userMessageOrMessages)) {
      messages.push(...userMessageOrMessages);
    } else {
      messages.push({ role: 'user', content: userMessageOrMessages });
    }

    try {
      const stream = await this.openai.chat.completions.create({
        model: options.model || config.dashScope.model,
        messages,
        temperature: options.temperature || 0.7,
        max_tokens: options.maxTokens || 2000,
        stream: true,
      });

      let fullContent = '';
      for await (const chunk of stream) {
        const content = chunk.choices[0]?.delta?.content || '';
        if (content) {
          fullContent += content;
          if (onChunk) {
            onChunk(content);
          }
        }
      }

      return fullContent;
    } catch (error) {
      logger.error('❌ DashScopeService streaming error:', error);
      throw error;
    }
  }
}

// 导出单例
export const dashScopeService = new DashScopeService();
