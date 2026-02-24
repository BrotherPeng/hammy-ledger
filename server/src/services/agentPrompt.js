import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

/**
 * Agent 系统提示词 — 仓鼠记账核心 Prompt
 *
 * 此提示词作为系统级指令注入每次大模型请求。
 * 维护时请确保与以下客户端代码保持同步：
 * - app/lib/domain/agent_service.dart     → Device Context 注入格式
 * - app/lib/data/db/database_helper.dart   → SQL 执行与 date_str 追加逻辑
 * - app/lib/core/utils/time_util.dart      → 时间工具方法
 */

// 从独立的 Markdown 文件中即时读取提示词文本，避免 JavaScript 模板字符串转义导致的格式问题
export const AGENT_SYSTEM_PROMPT = fs.readFileSync(path.join(__dirname, 'agent_system_prompt.md'), 'utf-8');
