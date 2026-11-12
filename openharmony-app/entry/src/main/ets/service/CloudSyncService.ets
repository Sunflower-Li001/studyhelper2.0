import http from '@ohos.net.http';
import { ForestStoreCodec } from '../storage/ForestStoreCodec';
import { ForestState } from '../model/ForestState';
import { TreeRecord } from '../model/TreeRecord';
import { ForestSnapshot } from '../model/ForestSnapshot';
import { CLOUD_HOST as DEPLOYMENT_CLOUD_HOST } from './LocalDeploymentConfig';
import { CLOUD_API_TOKEN, BRIDGE_TOKEN } from './LocalBridgeConfig';

export interface CloudData {
  snapshot: ForestSnapshot;
}

export class CloudSyncService {
  private static readonly CLOUD_HOST: string = DEPLOYMENT_CLOUD_HOST;

  static setCloudHost(host: string): void {
    (CloudSyncService.CLOUD_HOST as string) = host;
  }

  static getCloudHost(): string {
    return CloudSyncService.CLOUD_HOST;
  }

  /**
   * 上传森林快照到云端 (POST /api/save/:deviceId)
   */
  static async saveToCloud(deviceId: string, forestState: ForestState, records: TreeRecord[]): Promise<boolean> {
    const httpRequest: http.HttpRequest = http.createHttp();
    try {
      const snapshotJson: string = ForestStoreCodec.encode(forestState, records);
      const snapshotObj: Object = JSON.parse(snapshotJson);

      const url: string = `${CloudSyncService.CLOUD_HOST}/api/save/${CloudSyncService.sanitizeDeviceId(deviceId)}`;

      const response: http.HttpResponse = await httpRequest.request(url, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': CloudSyncService.authorization()
        },
        extraData: JSON.stringify(snapshotObj),
        connectTimeout: 10000,
        readTimeout: 10000,
        expectDataType: http.HttpDataType.OBJECT
      });

      return response.responseCode === 200;
    } catch (error) {
      return false;
    } finally {
      httpRequest.destroy();
    }
  }

  /**
   * 从云端加载森林快照 (GET /api/load/:deviceId)
   */
  static async loadFromCloud(deviceId: string): Promise<ForestSnapshot | null> {
    const httpRequest: http.HttpRequest = http.createHttp();
    try {
      const url: string = `${CloudSyncService.CLOUD_HOST}/api/load/${CloudSyncService.sanitizeDeviceId(deviceId)}`;

      const response: http.HttpResponse = await httpRequest.request(url, {
        method: http.RequestMethod.GET,
        header: { 'Authorization': CloudSyncService.authorization() },
        connectTimeout: 10000,
        readTimeout: 10000,
        expectDataType: http.HttpDataType.OBJECT
      });

      if (response.responseCode === 200 && response.result !== undefined && response.result !== null) {
        const resultStr: string = JSON.stringify(response.result);
        const cloudData: CloudData = JSON.parse(resultStr) as CloudData;
        if (cloudData.snapshot !== undefined && cloudData.snapshot !== null) {
          const snapshotStr: string = JSON.stringify(cloudData.snapshot);
          return ForestStoreCodec.decode(snapshotStr);
        }
      }
      return null;
    } catch (error) {
      return null;
    } finally {
      httpRequest.destroy();
    }
  }

  private static sanitizeDeviceId(deviceId: string): string {
    let result: string = '';
    for (let i = 0; i < deviceId.length; i++) {
      const ch: string = deviceId[i];
      if ((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9') || ch === '-' || ch === '_') {
        result += ch;
      } else {
        result += '_';
      }
    }
    return result;
  }

  private static authorization(): string {
    const token: string = CLOUD_API_TOKEN || BRIDGE_TOKEN;
    return token.length > 0 ? `Bearer ${token}` : '';
  }

  static async checkConnection(): Promise<boolean> {
    const httpRequest: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await httpRequest.request(`${CloudSyncService.CLOUD_HOST}/api/status`, {
        method: http.RequestMethod.GET,
        header: { 'Authorization': CloudSyncService.authorization() },
        connectTimeout: 5000,
        readTimeout: 5000
      });
      return response.responseCode === 200;
    } catch (error) {
      return false;
    } finally {
      httpRequest.destroy();
    }
  }
}

