import { LanEndpoint } from '../model/LanEndpoint';
import { LanProbeResult } from '../model/LanProbeResult';
import { PairingService } from './PairingService';

export class LanProbeService {
  static parsePort(portText: string): number {
    const port: number = Number(portText);
    if (port > 0 && port <= 65535) {
      return Math.floor(port);
    }
    return 0;
  }

  static createEndpoint(host: string, portText: string, pairCode: string): LanEndpoint {
    return {
      host: host.trim(),
      port: LanProbeService.parsePort(portText),
      pairCode: PairingService.normalizePairCode(pairCode)
    };
  }

  static validateClientEndpoint(endpoint: LanEndpoint): LanProbeResult {
    if (endpoint.host.length === 0) {
      return { ready: false, message: '' };
    }
    if (endpoint.port === 0) {
      return { ready: false, message: '' };
    }
    if (!PairingService.isValidPairCode(endpoint.pairCode)) {
      return { ready: false, message: '' };
    }
    return { ready: true, message: `Ready to connect ${endpoint.host}:${endpoint.port}` };
  }

  static validateServerEndpoint(endpoint: LanEndpoint): LanProbeResult {
    if (endpoint.port === 0) {
      return { ready: false, message: 'Listen port must be 1-65535' };
    }
    if (!PairingService.isValidPairCode(endpoint.pairCode)) {
      return { ready: false, message: 'Pair code must be 4 digits' };
    }
    return { ready: true, message: `Ready to listen on 0.0.0.0:${endpoint.port}` };
  }
}
