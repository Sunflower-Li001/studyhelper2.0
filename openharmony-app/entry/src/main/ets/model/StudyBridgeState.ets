export interface StudyForestInput {
  sessionId: string;
  mode: string;
  focus: string;
  totalTrees: number;
  healthyTrees: number;
  dormantEvents: number;
  growth: number;
  health: number;
  progress: number;
}

export interface StudyForestMessage extends StudyForestInput {
  version: number;
  room: string;
  publisherId: string;
  sequence: number;
}

export interface BridgeEnvironment {
  temp: number;
  humi: number;
  light: number;
}

export interface BridgeDevices {
  fan: boolean | null;
  led: boolean | null;
  pump: boolean | null;
}

export interface StudyBridgeState {
  version: number;
  room: string;
  source: string;
  connected: boolean;
  sensor: BridgeEnvironment | null;
  sensorFresh: boolean;
  devices: BridgeDevices;
  online: boolean;
}

export interface BridgeControl {
  requestId: string;
  device: string;
  action: boolean;
}

export interface BridgeControlResponse {
  requestId: string;
  status: string;
}
