import { FocusState } from '../model/FocusState';
import { TreeMood } from '../model/TreeMood';
import { TreeStage } from '../model/TreeStage';

export class TreeGrowthService {
  static readonly DORMANT_RECOVERY_GROWTH: number = 40;

  static nextGrowthScore(current: number, focusState: string, seconds: number): number {
    if (focusState === FocusState.FOCUSED) {
      return current + seconds;
    }
    if (focusState === FocusState.DISTRACTED) {
      return TreeGrowthService.clamp(current - seconds * 0.3, 0, 300);
    }
    if (focusState === FocusState.AWAY) {
      return TreeGrowthService.clamp(current - seconds * 0.8, 0, 300);
    }
    return current;
  }

  static nextHealthScore(current: number, focusState: string, seconds: number): number {
    let nextValue: number = current;
    if (focusState === FocusState.FOCUSED) {
      nextValue += seconds * 0.2;
    } else if (focusState === FocusState.DISTRACTED) {
      nextValue -= seconds * 0.3;
    } else if (focusState === FocusState.AWAY) {
      nextValue -= seconds * 0.8;
    }
    return TreeGrowthService.clamp(nextValue, 0, 100);
  }

  static getStage(growthScore: number): string {
    if (growthScore >= 120) {
      return TreeStage.BIG_TREE;
    }
    if (growthScore >= 60) {
      return TreeStage.SMALL_TREE;
    }
    if (growthScore >= 20) {
      return TreeStage.SPROUT;
    }
    return TreeStage.SEED;
  }

  static getMood(healthScore: number): string {
    if (healthScore >= 80) {
      return TreeMood.HEALTHY;
    }
    if (healthScore >= 50) {
      return TreeMood.DRY;
    }
    if (healthScore >= 10) {
      return TreeMood.WITHERED;
    }
    return TreeMood.DEAD;
  }

  static clamp(value: number, min: number, max: number): number {
    if (value < min) {
      return min;
    }
    if (value > max) {
      return max;
    }
    return value;
  }
}
