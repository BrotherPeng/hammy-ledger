import express from 'express';
import cors from 'cors';
import morgan from 'morgan';
import { createServer } from 'http';
import { Server } from 'socket.io';
import { config } from './lib/config.js';
import { logger } from './utils/logger.js';
import { dashScopeService } from './services/dashScopeService.js';
import { socketService } from './services/socketService.js';

// 导入路由
import asrRoutes from './routes/asr.js';
import chatRoutes from './routes/chat.js';

const app = express();
const httpServer = createServer(app);

// Socket.IO 配置
const io = new Server(httpServer, {
  cors: {
    origin: '*', // 生产环境应该限制具体域名
    methods: ['GET', 'POST']
  }
});

// 初始化 Socket.IO 服务
socketService.init(io);

// 中间件
app.use(cors());
app.use(morgan('combined'));
app.use(express.json());
app.use(express.urlencoded({ extended: true }));

// 初始化服务
dashScopeService.initialize();

// 路由
app.use('/v1/audio', asrRoutes);
app.use('/v1/chat', chatRoutes);

// 健康检查
app.get('/health', (req, res) => {
  res.json({ status: 'ok', timestamp: new Date().toISOString() });
});

// 错误处理中间件
app.use((err, req, res, next) => {
  logger.error('Server error:', err);
  res.status(500).json({
    error: 'Internal server error',
    message: err.message
  });
});

// 启动服务器
const PORT = config.server.port;
httpServer.listen(PORT, '0.0.0.0', () => {
  logger.info(`🚀 Server running on port ${PORT} at 0.0.0.0`);
  logger.info(`📝 Environment: ${config.server.env}`);
});

export default app;
