/** @returns {{temp:number,humi:number,light:number}|null} */
export function telemetry(value) {
  if (!value || typeof value !== 'object') return null;
  const limits = {temp: [-50, 100], humi: [0, 100], light: [0, 200000]};
  const result = {};
  for (const key of Object.keys(limits)) {
    const n = value[key];
    if (typeof n !== 'number' || !Number.isFinite(n) || n < limits[key][0] || n > limits[key][1]) return null;
    result[key] = n;
  }
  return result;
}
export function pose(value) {
  if (!value || !Array.isArray(value.p) || !Array.isArray(value.q) || value.p.length !== 3 || value.q.length !== 4) return null;
  if (![...value.p, ...value.q].every(n => typeof n === 'number' && Number.isFinite(n))) return null;
  if (value.p.some(n => Math.abs(n) > 50)) return null;
  const length = Math.hypot(...value.q);
  if (length < .9 || length > 1.1) return null;
  return {p: [...value.p], q: value.q.map(n => n / length)};
}
/** @returns {Partial<{fan:boolean,led:boolean,pump:boolean}>|null} */
export function actuators(value) {
  if (!value || typeof value !== 'object') return null;
  const out = {};
  for (const key of ['fan', 'led', 'pump']) if (typeof value[key] === 'boolean') out[key] = value[key];
  return Object.keys(out).length ? out : null;
}
/** @returns {{devices:Partial<{fan:boolean|null,led:boolean|null,pump:boolean|null}>,meta:{online:boolean|null,manual:number,pumpLockout:boolean,policy:number}}|null} */
export function deviceReport(value) {
  if (!value || typeof value !== 'object') return null;
  if ('online' in value && typeof value.online !== 'boolean') return null;
  if ('manual' in value && (!Number.isInteger(value.manual) || value.manual < 0 || value.manual > 7)) return null;
  if ('pumpLockout' in value && typeof value.pumpLockout !== 'boolean') return null;
  const devices = {};
  for (const key of ['fan', 'led', 'pump']) if (typeof value[key] === 'boolean' || value[key] === null) devices[key] = value[key];
  if (value.online === false) Object.assign(devices, {fan:null,led:null,pump:null});
  if (!Object.keys(devices).length) return null;
  return {devices,meta:{online:value.online ?? null,manual:value.manual ?? 0,pumpLockout:value.pumpLockout === true,policy:value.policy === 1 ? 1 : 0}};
}
/** Expire each device independently so a pump-only report cannot refresh an old fan state. */
export function expireDevices(devices, seen, now) {
  let result=devices;
  for (const key of ['fan','led','pump']) if (devices[key] !== null && (!seen[key] || now-seen[key]>20000)) {
    if (result === devices) result={...devices};
    result[key]=null;
  }
  return result;
}
export function wireCommand(device, action) {
  if (!['fan', 'led', 'pump'].includes(device) || typeof action !== 'boolean') throw new Error('Invalid command');
  // The uploaded gateway matches the exact substring "action":1 / "action":0.
  return JSON.stringify({device, action: action ? 1 : 0});
}
export function automaticLight(lux, previous) { return lux < 1000 ? true : lux > 1400 ? false : previous; }
export function roomName(value) { return /^[a-zA-Z0-9-]{3,32}$/.test(value || '') ? value : 'studio-01'; }
