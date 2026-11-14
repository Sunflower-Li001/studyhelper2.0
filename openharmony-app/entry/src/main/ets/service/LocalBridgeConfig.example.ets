// Copy to LocalBridgeConfig.ets. Keep the real local file out of Git.
export const BRIDGE_ENABLED: boolean = false;
export const BRIDGE_URL: string = 'http://YOUR_BRIDGE_HOST:8081';
export const BRIDGE_ROOM: string = 'studio-01';
// Also authenticates the HTTPS ASR/TTS gateway when using cloud deployment.
export const BRIDGE_TOKEN: string = '';
// Optional separate token for forest snapshots; falls back to BRIDGE_TOKEN.
export const CLOUD_API_TOKEN: string = '';
