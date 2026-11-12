/**
 * 智学陪伴 - 云同步 + 语音识别服务端
 * 部署方式：Node.js >= 18
 *
 * 启动命令：
 *   npm install
 *   node server.js
 *
 * API 文档：
 *   POST /api/save/:deviceId    — 保存森林快照
 *   GET  /api/load/:deviceId    — 读取森林快照
 *   GET  /api/list/:deviceId    — 读取设备所有快照列表
 *   GET  /api/status            — 服务健康检查
 *   POST /api/stt               — 语音转文字（接收 pcm 音频）
 *   GET  /api/stt/model         — 下载语音模型进度查询
 */
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const {createBridge} = require('./bridge');

const PORT = Number(process.env.PORT || 8081);
const HOST = process.env.HOST || '127.0.0.1';
const bridge = createBridge({mode: process.env.BRIDGE_MODE || 'off', room: process.env.BRIDGE_ROOM || 'studio-01',
  token: process.env.BRIDGE_TOKEN || '', lightPolicy: process.env.BRIDGE_LIGHT_POLICY === 'true',
  mqttUrl: process.env.MQTT_URL, mqttUser: process.env.MQTT_USERNAME, mqttPassword: process.env.MQTT_PASSWORD});
const DATA_DIR = path.join(__dirname, 'data');
const MODEL_DIR = path.join(__dirname, 'model');

// 确保数据目录存在
if (!fs.existsSync(DATA_DIR)) {
  fs.mkdirSync(DATA_DIR, { recursive: true });
}

// ── 语音识别引擎（Vosk，延迟初始化）──
let voskEngine = null;
let voskModel = null;
let modelReady = false;

function initVosk() {
  try {
    const vosk = require('vosk');
    if (fs.existsSync(MODEL_DIR)) {
      voskModel = new vosk.Model(MODEL_DIR);
      voskEngine = new vosk.Recognizer({ model: voskModel, sampleRate: 16000 });
      modelReady = true;
      console.log('  语音模型已加载');
    } else {
      console.log('  语音模型目录不存在: ' + MODEL_DIR);
      console.log('  请从 https://alphacephei.com/vosk/models 下载模型');
      console.log('  解压后放入 cloud-server/model/ 目录');
    }
  } catch (e) {
    console.log('  Vosk 未安装，STT 不可用 — 使用回退模式');
    console.log('  点击 🎤 会直接写入测试文字');
  }
}

// 在启动时尝试初始化
initVosk();

function getSnapshotDir(deviceId) {
  const safe = deviceId.replace(/[^a-zA-Z0-9_-]/g, '');
  const dir = path.join(DATA_DIR, safe);
  if (!fs.existsSync(dir)) {
    fs.mkdirSync(dir, { recursive: true });
  }
  return dir;
}

function getSnapshotFiles(deviceId) {
  const dir = getSnapshotDir(deviceId);
  return fs.readdirSync(dir)
    .filter(f => f.endsWith('.json'))
    .sort()
    .reverse();
}

function parseBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    req.on('data', (chunk) => chunks.push(chunk));
    req.on('end', () => {
      const raw = Buffer.concat(chunks).toString('utf-8');
      try {
        resolve(JSON.parse(raw));
      } catch {
        reject(new Error('invalid JSON'));
      }
    });
    req.on('error', reject);
  });
}

function sendJson(res, statusCode, data) {
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
  });
  res.end(JSON.stringify(data));
}

const server = http.createServer(async (req, res) => {
  if (await bridge.handle(req, res)) return;
  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type',
    });
    return res.end();
  }

  const url = new URL(req.url, `http://${req.headers.host}`);
  const pathname = url.pathname;

  try {
    if (req.method === 'GET' && pathname === '/api/status') {
      return sendJson(res, 200, {
        status: 'ok',
        uptime: process.uptime(),
        memoryUsage: process.memoryUsage().rss,
      });
    }

    // ── 保存快照（每次保存都生成带时间戳的文件）──
    if (req.method === 'POST' && pathname.startsWith('/api/save/')) {
      const deviceId = pathname.replace('/api/save/', '');
      if (!deviceId) {
        return sendJson(res, 400, { error: 'missing deviceId' });
      }
      const body = await parseBody(req);
      const dir = getSnapshotDir(deviceId);
      const timestamp = Date.now();
      const fileName = `snapshot_${timestamp}.json`;
      const filePath = path.join(dir, fileName);
      const data = JSON.stringify({
        deviceId,
        id: timestamp,
        createdAt: new Date(timestamp).toISOString(),
        snapshot: body,
        savedAt: Date.now(),
      });
      fs.writeFileSync(filePath, data, 'utf-8');

      // 保留最近 50 条，删除旧的
      const files = getSnapshotFiles(deviceId);
      while (files.length > 50) {
        const oldFile = files.pop();
        fs.unlinkSync(path.join(dir, oldFile));
      }

      return sendJson(res, 200, { success: true, deviceId, id: timestamp, savedAt: Date.now() });
    }

    // ── 读取最新快照（客户端用这个）──
    if (req.method === 'GET' && pathname.startsWith('/api/load/')) {
      const deviceId = pathname.replace('/api/load/', '');
      if (!deviceId) {
        return sendJson(res, 400, { error: 'missing deviceId' });
      }
      const files = getSnapshotFiles(deviceId);
      if (files.length === 0) {
        return sendJson(res, 404, { error: 'no snapshot found', deviceId });
      }
      const latestFile = path.join(getSnapshotDir(deviceId), files[0]);
      const raw = fs.readFileSync(latestFile, 'utf-8');
      const parsed = JSON.parse(raw);
      return sendJson(res, 200, parsed);
    }

    // ── 读取设备所有快照列表 ──
    if (req.method === 'GET' && pathname.startsWith('/api/list/')) {
      const deviceId = pathname.replace('/api/list/', '');
      if (!deviceId) {
        return sendJson(res, 400, { error: 'missing deviceId' });
      }
      const files = getSnapshotFiles(deviceId);
      const list = files.map((f) => {
        const filePath = path.join(getSnapshotDir(deviceId), f);
        const raw = fs.readFileSync(filePath, 'utf-8');
        const parsed = JSON.parse(raw);
        return { id: parsed.id, createdAt: parsed.createdAt };
      });
      return sendJson(res, 200, { deviceId, count: list.length, snapshots: list });
    }

    // ── 语音转文字（STT）──
    if (req.method === 'POST' && pathname === '/api/stt') {
      if (!modelReady) {
        // 回退模式：返回模拟文字
        const fallbackTexts = ['我需要专注学习', '今天学习数学', '帮我计时25分钟', '我要开始专注了', '打开摄像头检测', '结束本次学习'];
        const text = fallbackTexts[Math.floor(Math.random() * fallbackTexts.length)];
        return sendJson(res, 200, { text, confidence: 1.0, fallback: true });
      }
      const chunks = [];
      for await (const chunk of req) {
        chunks.push(chunk);
      }
      const audioBuf = Buffer.concat(chunks);
      if (audioBuf.length < 100) {
        return sendJson(res, 400, { error: '音频数据过短' });
      }
      voskEngine.acceptWaveform(audioBuf);
      const result = voskEngine.result();
      const text = result.text || '';
      voskEngine.reset();
      return sendJson(res, 200, { text, confidence: result.confidence });
    }

    sendJson(res, 404, { error: 'not found' });
  } catch (err) {
    sendJson(res, 500, { error: err.message });
  }
});

server.requestTimeout = 15000;
server.headersTimeout = 10000;
server.on('close', () => bridge.close());
server.listen(PORT, HOST, () => {
  console.log(`🌳 智学陪伴云同步+语音服务运行中`);
  console.log(`   HTTP: http://${HOST}:${server.address().port}`);
  console.log(`   学习环境桥接: ${process.env.BRIDGE_MODE || 'off'}（演示数据与实物消息隔离）`);
  console.log(`   状态: GET  /api/status`);
  console.log(`   保存: POST /api/save/:deviceId`);
  console.log(`   读取最新: GET  /api/load/:deviceId`);
  console.log(`   列表: GET  /api/list/:deviceId`);
  console.log(`   语音识别: POST /api/stt`);
  console.log(`   语音模型就绪: ${modelReady}`);
});
