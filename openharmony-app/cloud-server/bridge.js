const crypto = require('node:crypto');

const DEVICES = ['fan', 'led', 'pump'];
const MODES = ['idle', 'learning', 'paused', 'rest', 'finished'];
const FOCUS = ['learning', 'distracted', 'away', 'unknown'];
const id = value => typeof value === 'string' && /^[a-zA-Z0-9_-]{1,64}$/.test(value);
const number = (value, min, max) => typeof value === 'number' && Number.isFinite(value) && value >= min && value <= max;
const object = value => value !== null && typeof value === 'object' && !Array.isArray(value);
function fail(status, message) { throw Object.assign(new Error(message), {status}); }

function validateForest(value, room) {
  if (!object(value) || value.version !== 1 || value.room !== room || !id(value.publisherId)
      || !id(value.sessionId) || !Number.isSafeInteger(value.sequence) || value.sequence < 1
      || !MODES.includes(value.mode) || !FOCUS.includes(value.focus)
      || !Number.isSafeInteger(value.totalTrees) || !number(value.totalTrees, 0, 100000)
      || !Number.isSafeInteger(value.healthyTrees) || !number(value.healthyTrees, 0, value.totalTrees)
      || !Number.isSafeInteger(value.dormantEvents) || !number(value.dormantEvents, 0, 100000)
      || !number(value.growth, 0, 1) || !number(value.health, 0, 100)
      || !number(value.progress, 0, 1)) fail(400, 'Invalid forest state');
  // Whitelist fields: images, task names and student identities are never forwarded.
  return Object.fromEntries(['version', 'room', 'publisherId', 'sessionId', 'sequence', 'mode', 'focus',
    'totalTrees', 'healthyTrees', 'dormantEvents', 'growth', 'health', 'progress'].map(key => [key, value[key]]));
}

class StudyBridge {
  constructor({mode = 'off', room = 'studio-01', lightPolicy = false, now = Date.now, publish = () => {}} = {}) {
    if (!['off', 'demo', 'live'].includes(mode) || !/^[a-zA-Z0-9-]{3,32}$/.test(room)) throw new Error('Invalid bridge configuration');
    Object.assign(this, {mode, room, lightPolicy, now, publish});
    this.connected = mode === 'demo';
    this.sensor = null;
    this.sensorAt = 0;
    this.devices = {fan: null, led: null, pump: null};
    this.seen = {fan: 0, led: 0, pump: 0};
    this.online = false;
    this.manual = 0;
    this.pumpLockout = false;
    this.forest = null;
    this.forestAt = 0;
    this.revision = 0;
    this.commands = new Map();
    this.manualLightUntil = 0;
    this.policyLightUntil = 0;
    this.policyLightTarget = null;
    this.pumpOffAt = 0;
    this.commandCounter = 0;
  }

  setConnected(connected) {
    this.connected = Boolean(connected);
    if (!connected) {
      this.sensor = null;
      this.sensorAt = 0;
      this.online = false;
      this.devices = {fan: null, led: null, pump: null};
      this.seen = {fan: 0, led: 0, pump: 0};
      for (const command of this.commands.values()) if (command.status === 'awaiting_report') command.status = 'disconnected';
    }
  }

  ingest(topic, value, {retain = false} = {}) {
    if (retain || !this.connected || !object(value)) return false;
    const now = this.now();
    if (topic === 'gateway/sensor') {
      if (!number(value.temp, -50, 100) || !number(value.humi, 0, 100) || !number(value.light, 0, 200000)) return false;
      this.sensor = {temp: value.temp, humi: value.humi, light: value.light};
      this.sensorAt = now;
      return true;
    }
    if (topic !== 'gateway/state' || ('online' in value && typeof value.online !== 'boolean')
        || ('manual' in value && (!Number.isInteger(value.manual) || !number(value.manual, 0, 7)))
        || ('pumpLockout' in value && typeof value.pumpLockout !== 'boolean')) return false;
    const reported = DEVICES.filter(key => key in value);
    if (!reported.length || reported.some(key => value[key] !== null && typeof value[key] !== 'boolean')) return false;
    if (value.online === false) {
      this.online = false;
      this.devices = {fan: null, led: null, pump: null};
      this.seen = {fan: 0, led: 0, pump: 0};
      return true;
    }
    if (value.online === true) this.online = true;
    if ('manual' in value) this.manual = value.manual;
    if ('pumpLockout' in value) this.pumpLockout = value.pumpLockout;
    for (const key of reported) {
      this.devices[key] = value[key];
      this.seen[key] = value[key] === null ? 0 : now;
      for (const command of this.commands.values()) {
        if (command.status === 'awaiting_report' && command.device === key && now >= command.sentAt && command.action === value[key]) {
          command.status = 'observed';
          command.reportedAt = now;
        }
      }
    }
    if (reported.includes('led') && this.policyLightTarget !== null && value.led !== this.policyLightTarget) this.policyLightUntil = 0;
    return true;
  }

  updateForest(value) {
    const next = validateForest(value, this.room);
    if (this.forest?.publisherId === next.publisherId && next.sequence <= this.forest.sequence) fail(409, 'Out-of-order forest state');
    this.forest = next;
    this.forestAt = this.now();
    this.revision++;
    this.tick();
    return {accepted: true, revision: this.revision};
  }

  status() {
    const now = this.now();
    const devices = Object.fromEntries(DEVICES.map(key => [key, this.connected && this.online && this.seen[key] && now - this.seen[key] <= 20000 ? this.devices[key] : null]));
    const sensorFresh = Boolean(this.connected && this.sensor && now - this.sensorAt <= 15000);
    return {version: 1, room: this.room, source: this.mode, connected: this.connected,
      sensor: sensorFresh ? this.sensor : null, sensorFresh, devices,
      online: this.connected && this.online && DEVICES.some(key => devices[key] !== null),
      manual: this.manual, pumpLockout: this.pumpLockout, lightPolicy: this.lightPolicy,
      forest: this.forest ? {...this.forest, revision: this.revision, fresh: now - this.forestAt <= 10000} : null,
      commands: [...this.commands.values()].slice(-12).map(value => ({...value}))};
  }

  command(value, policy = false) {
    if (!object(value) || !id(value.requestId) || value.requestId.length < 8 || !DEVICES.includes(value.device)
        || typeof value.action !== 'boolean') fail(400, 'Invalid device command');
    const {requestId, device, action} = value;
    const durationMs = device === 'pump' && action ? value.durationMs : 0;
    if (device === 'pump' && action && (value.confirmed !== true || !Number.isInteger(durationMs) || !number(durationMs, 500, 5000))) {
      fail(400, 'Pump start requires confirmation and a duration of 500–5000 ms');
    }
    const fingerprint = JSON.stringify({device, action, durationMs});
    const existing = this.commands.get(requestId);
    if (existing) {
      if (existing.fingerprint !== fingerprint) fail(409, 'Request ID already used');
      return {...existing};
    }
    const state = this.status();
    if (!this.connected || this.mode === 'off') fail(503, 'Bridge is not connected');
    if (action && (!state.online || state.devices[device] === null)) fail(409, 'Fresh actuator report required');
    if (device === 'pump' && action && (this.pumpLockout || this.pumpOffAt)) fail(409, 'Pump is locked or already running');
    if (this.commands.size >= 256) {
      const oldest = this.commands.entries().next().value;
      if (oldest && this.now() - oldest[1].sentAt < 300000) fail(429, 'Too many device commands');
      this.commands.delete(oldest[0]);
    }
    const sentAt = this.now();
    const command = {requestId, device, action, durationMs, sentAt, status: 'awaiting_report', fingerprint};
    this.commands.set(requestId, command);
    try {
      // Wire format deliberately matches the unmodified STM32 gateway parser.
      this.publish('gateway/control', JSON.stringify({device, action: action ? 1 : 0}));
      if (device === 'led' && !policy) this.manualLightUntil = sentAt + 60000;
      if (device === 'led' && policy) { this.policyLightUntil = sentAt + 60000; this.policyLightTarget = action; }
      if (device === 'pump') this.pumpOffAt = action ? sentAt + durationMs : 0;
      if (this.mode === 'demo') {
        this.ingest('gateway/state', {...this.devices, [device]: action, online: true, manual: this.manual | (device === 'fan' ? 1 : device === 'led' ? 2 : 4)});
      }
    } catch {
      command.status = 'publish_failed';
      fail(503, 'Device command could not be published');
    }
    return {...command};
  }

  tick() {
    const now = this.now();
    for (const command of this.commands.values()) {
      if (command.status === 'awaiting_report' && now - command.sentAt > 10000) command.status = 'timed_out';
    }
    if (this.pumpOffAt && now >= this.pumpOffAt) {
      if (this.connected) {
        this.pumpOffAt = 0;
        try { this.command({requestId: `pump-stop-${++this.commandCounter}`, device: 'pump', action: false}, true); }
        catch { this.pumpOffAt = now + 1000; }
      }
    }
    const state = this.status();
    if (!this.lightPolicy || !state.forest?.fresh || state.forest.mode !== 'learning' || !state.sensorFresh
        || !state.online || state.devices.led === null || now < this.manualLightUntil
        || ((this.manual & 2) && now >= this.policyLightUntil)) return;
    const next = state.sensor.light < 1000 ? true : state.sensor.light > 1400 ? false : state.devices.led;
    if (next === state.devices.led || [...this.commands.values()].some(c => c.device === 'led' && c.status === 'awaiting_report')) return;
    this.command({requestId: `light-policy-${++this.commandCounter}`, device: 'led', action: next}, true);
  }

  demo(value) {
    if (this.mode !== 'demo') fail(403, 'Demo input is disabled outside demo mode');
    if (!object(value) || !object(value.sensor) || !object(value.devices)) fail(400, 'Invalid demo input');
    if (!DEVICES.every(key => typeof value.devices[key] === 'boolean')
        || !number(value.sensor.temp, -50, 100) || !number(value.sensor.humi, 0, 100) || !number(value.sensor.light, 0, 200000)) fail(400, 'Invalid demo input');
    this.ingest('gateway/state', {...value.devices, online: true, manual: 0, pumpLockout: false});
    this.ingest('gateway/sensor', value.sensor);
    this.tick();
    return this.status();
  }
}

function readJson(req) {
  return new Promise((resolve, reject) => {
    const chunks = []; let size = 0; let failed = false;
    req.on('data', chunk => {
      size += chunk.length;
      if (size > 16384) { if (!failed) reject(Object.assign(new Error('Request body too large'), {status: 413})); failed = true; return; }
      if (!failed) chunks.push(chunk);
    });
    req.on('end', () => {
      if (failed) return;
      try { resolve(JSON.parse(Buffer.concat(chunks).toString('utf8'))); }
      catch { reject(Object.assign(new Error('Invalid JSON'), {status: 400})); }
    });
    req.on('error', reject);
  });
}

function createBridge({mode = 'off', room = 'studio-01', token = '', lightPolicy = false, mqttUrl = '', mqttUser, mqttPassword, now} = {}, deps = {}) {
  if (mode !== 'off' && (token.length < 16 || token.startsWith('YOUR_'))) throw new Error('BRIDGE_TOKEN must be a private token of at least 16 characters');
  if (mode === 'live' && !/^(mqtt|mqtts|ws|wss):\/\//.test(mqttUrl)) throw new Error('MQTT_URL is required for live mode');
  let client;
  const core = new StudyBridge({mode, room, lightPolicy, now, publish(topic, payload) {
    if (mode === 'live') {
      if (!client?.connected) fail(503, 'Broker is disconnected');
      client.publish(topic, payload, {qos: 0, retain: false}, error => { if (error) core.setConnected(false); });
    }
  }});
  if (mode === 'live') {
    const connect = deps.connect || require('mqtt').connect;
    client = connect(mqttUrl, {username: mqttUser, password: mqttPassword, clean: true, queueQoSZero: false,
      reconnectPeriod: 3000, connectTimeout: 5000, rejectUnauthorized: true});
    client.on('connect', () => client.subscribe(['gateway/sensor', 'gateway/state'], {qos: 0}, error => core.setConnected(!error)));
    for (const event of ['offline', 'close', 'error']) client.on(event, () => core.setConnected(false));
    client.on('message', (topic, payload, packet) => {
      if (payload.length > 2048) return;
      try { core.ingest(topic, JSON.parse(payload.toString()), packet); core.tick(); } catch { /* Invalid telemetry cannot change known state. */ }
    });
  }
  const timer = setInterval(() => { try { core.tick(); } catch { /* Status remains available when a control attempt fails. */ } }, 500);
  timer.unref();
  const digest = value => crypto.createHash('sha256').update(value).digest();
  function send(res, status, value) {
    res.writeHead(status, {'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store',
      'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'Content-Type, Authorization', 'Access-Control-Allow-Methods': 'GET, POST, OPTIONS'});
    res.end(JSON.stringify(value));
  }
  return {core,
    async handle(req, res) {
      let pathname;
      try { pathname = new URL(req.url, 'http://localhost').pathname; }
      catch { send(res, 400, {error: 'Invalid request URL'}); return true; }
      if (!pathname.startsWith('/api/bridge/')) return false;
      if (req.method === 'OPTIONS') { send(res, 204, null); return true; }
      if (mode === 'off') { send(res, 503, {error: 'Bridge is disabled'}); return true; }
      const supplied = req.headers.authorization || '';
      if (supplied.length > 512 || !crypto.timingSafeEqual(digest(supplied), digest(`Bearer ${token}`))) {
        send(res, 401, {error: 'Bridge authentication required'}); return true;
      }
      try {
        if (req.method === 'GET' && pathname === '/api/bridge/status') send(res, 200, core.status());
        else if (req.method === 'POST' && pathname === '/api/bridge/forest') send(res, 200, core.updateForest(await readJson(req)));
        else if (req.method === 'POST' && pathname === '/api/bridge/control') send(res, 202, core.command(await readJson(req)));
        else if (req.method === 'POST' && pathname === '/api/bridge/demo') send(res, 200, core.demo(await readJson(req)));
        else send(res, 404, {error: 'Bridge route not found'});
      } catch (error) { send(res, error.status || 500, {error: error.status ? error.message : 'Bridge request failed'}); }
      return true;
    },
    close() { clearInterval(timer); client?.end(true); }
  };
}

module.exports = {StudyBridge, createBridge, validateForest};
