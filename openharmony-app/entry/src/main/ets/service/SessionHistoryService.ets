import { TreeRecord } from '../model/TreeRecord';
import { RewardLevel } from '../model/RewardLevel';

export class SessionHistoryService {
  static createRecord(taskName: string, focusedSeconds: number, distractedSeconds: number, awaySeconds: number,
    focusRate: number, rewardLevel: string, unconfirmedSeconds: number = 0): TreeRecord {
    return {
      taskName: taskName,
      focusedSeconds: focusedSeconds,
      distractedSeconds: distractedSeconds,
      awaySeconds: awaySeconds,
      unconfirmedSeconds: unconfirmedSeconds,
      focusRate: focusRate,
      rewardLevel: rewardLevel,
      createdAt: Date.now()
    };
  }

  static getRecordText(record: TreeRecord): string {
    if (record.rewardLevel === RewardLevel.PENDING) {
      return `${record.taskName} | 暂不评级 | 已确认学习 ${record.focusedSeconds}s | 待确认 ${record.unconfirmedSeconds ?? 0}s`;
    }
    return `${record.taskName} | ${record.rewardLevel} | ${record.focusRate}% | ${record.focusedSeconds}s`;
  }

  static prependRecord(records: TreeRecord[], record: TreeRecord, maxCount: number): TreeRecord[] {
    const nextRecords: TreeRecord[] = [record];
    for (let index = 0; index < records.length && nextRecords.length < maxCount; index += 1) {
      nextRecords.push(records[index]);
    }
    return nextRecords;
  }
}
