import { RewardLevel } from '../model/RewardLevel';

export class ForestService {
  static getDensityText(totalTrees: number, healthyTrees: number): string {
    if (totalTrees === 0) {
      return 'Empty land';
    }
    if (healthyTrees >= 8) {
      return 'Dense forest';
    }
    if (healthyTrees >= 4) {
      return 'Growing forest';
    }
    return 'Small grove';
  }

  static isHealthyTree(rewardLevel: string): boolean {
    return rewardLevel === RewardLevel.GOLD || rewardLevel === RewardLevel.SILVER;
  }

  static isWitheredTree(rewardLevel: string): boolean {
    return rewardLevel === RewardLevel.BRONZE;
  }
}
