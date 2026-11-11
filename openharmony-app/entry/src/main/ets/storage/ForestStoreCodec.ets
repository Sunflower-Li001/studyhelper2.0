import { ForestSnapshot } from '../model/ForestSnapshot';
import { ForestState } from '../model/ForestState';
import { TreeRecord } from '../model/TreeRecord';
import { systemDateTime } from '@kit.BasicServicesKit';

export class ForestStoreCodec {
  static encode(forestState: ForestState, records: TreeRecord[]): string {
    const snapshot: ForestSnapshot = {
      forestState: forestState,
      records: records,
      updatedAt: systemDateTime.getTime()
    };
    return JSON.stringify(snapshot);
  }

  static decode(snapshotText: string): ForestSnapshot | null {
    try {
      const obj: Object = JSON.parse(snapshotText);
      if (obj === null || typeof obj !== 'object' || Array.isArray(obj)) { return null; }
      const root: Record<string, Object> = obj as Record<string, Object>;
      const rawState: Object = root['forestState'];
      if (rawState === null || typeof rawState !== 'object' || Array.isArray(rawState) || !Array.isArray(root['records'])
          || !ForestStoreCodec.isCount(root['updatedAt'])) { return null; }
      const state: Record<string, Object> = rawState as Record<string, Object>;
      const fields: string[] = ['totalTrees', 'healthyTrees', 'witheredTrees', 'deadTrees', 'dormantTrees', 'totalFocusedSeconds'];
      for (let i = 0; i < fields.length; i++) {
        if (!ForestStoreCodec.isCount(state[fields[i]])) { return null; }
      }
      const records: Object[] = root['records'] as Object[];
      if (records.length > 100) { return null; }
      for (let i = 0; i < records.length; i++) {
        if (records[i] === null || typeof records[i] !== 'object' || Array.isArray(records[i])) { return null; }
        const record: Record<string, Object> = records[i] as Record<string, Object>;
        if (typeof record['taskName'] !== 'string' || typeof record['rewardLevel'] !== 'string'
            || !ForestStoreCodec.isCount(record['createdAt']) || !ForestStoreCodec.isCount(record['focusedSeconds'])
            || !ForestStoreCodec.isCount(record['distractedSeconds']) || !ForestStoreCodec.isCount(record['awaySeconds'])
            || !ForestStoreCodec.isCount(record['focusRate']) || (record['focusRate'] as number) > 100
            || (record['unconfirmedSeconds'] !== undefined && !ForestStoreCodec.isCount(record['unconfirmedSeconds']))) { return null; }
      }
      return obj as ForestSnapshot;
    } catch (error) {
      return null;
    }
  }

  /**
   * 解码为 ForestState 和 TreeRecord[]，用于云同步加载
   */
  static decodeToParts(snapshotText: string): ForestSnapshot | null {
    return ForestStoreCodec.decode(snapshotText);
  }

  private static isCount(value: Object): boolean {
    return typeof value === 'number' && Number.isSafeInteger(value as number) && (value as number) >= 0;
  }
}
