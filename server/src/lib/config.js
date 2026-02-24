import dotenv from 'dotenv';

// 加载环境变量
dotenv.config();

export const config = {
  // 阿里云配置
  dashScope: {
    apiKey: process.env.DASHSCOPE_API_KEY,
    baseURL: process.env.DASHSCOPE_BASE_URL,
    model: process.env.DASHSCOPE_MODEL,
    // 实时语音识别配置
    asr: {
      baseUrl: 'wss://dashscope.aliyuncs.com/api-ws/v1/realtime',
      model: 'qwen3-asr-flash-realtime',
      sampleRate: 16000,
      language: 'zh',
      enableServerVad: true,
    },
  },

  // 服务配置
  server: {
    port: parseInt(process.env.PORT || '3000', 10),
    env: process.env.NODE_ENV || 'development',
  },
};
