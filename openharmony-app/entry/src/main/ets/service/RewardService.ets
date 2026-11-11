import { RewardLevel } from '../model/RewardLevel';

export class RewardService {
  static getSessionRewardLevel(focusedSeconds: number, distractedSeconds: number,
    awaySeconds: number, unconfirmedSeconds: number): string {
    if (unconfirmedSeconds > 0 || focusedSeconds + distractedSeconds + awaySeconds === 0) {
      return RewardLevel.PENDING;
    }
    return RewardService.getRewardLevel(RewardService.getFocusRate(focusedSeconds, distractedSeconds, awaySeconds));
  }

  static getFocusRate(focusedSeconds: number, distractedSeconds: number, awaySeconds: number): number {
    const total: number = focusedSeconds + distractedSeconds + awaySeconds;
    if (total === 0) {
      return 0;
    }
    return Math.round(focusedSeconds * 100 / total);
  }

  static getRewardLevel(focusRate: number): string {
    if (focusRate >= 90) {
      return RewardLevel.GOLD;
    }
    if (focusRate >= 75) {
      return RewardLevel.SILVER;
    }
    if (focusRate >= 60) {
      return RewardLevel.BRONZE;
    }
    return RewardLevel.FAILED;
  }

  static getRewardText(rewardLevel: string): string {
    if (rewardLevel === RewardLevel.PENDING) {
      return '证据不足，暂不评级';
    }
    if (rewardLevel === RewardLevel.GOLD) {
      return 'Gold tree';
    }
    if (rewardLevel === RewardLevel.SILVER) {
      return 'Healthy tree';
    }
    if (rewardLevel === RewardLevel.BRONZE) {
      return 'Normal tree';
    }
    return 'Failed tree';
  }
}
