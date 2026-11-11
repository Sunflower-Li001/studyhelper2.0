export class ForestVisualService {
  static getForestVisualText(totalTrees: number, healthyTrees: number, witheredTrees: number, deadTrees: number, dormantTrees: number): string {
    if (totalTrees === 0) {
      return '🌱 森林空空如也，开始专注之旅吧！';
    }
    const healthPercent: number = Math.max(0, Math.min(100, Math.round(healthyTrees / totalTrees * 100)));
    let healthDesc: string = '🌲';
    if (healthPercent >= 80) {
      healthDesc = '🌳🌳🌳 森林欣欣向荣！';
    } else if (healthPercent >= 50) {
      healthDesc = '🌳🌳 森林茁壮成长中';
    } else if (healthPercent >= 30) {
      healthDesc = '🌳 森林需要更多关爱';
    } else {
      healthDesc = '🍂 请多多专注，拯救森林吧';
    }
    let statusLines: string = `${healthDesc} 健康 ${healthPercent}% (${healthyTrees}/${totalTrees})`;
    if (dormantTrees > 0) {
      statusLines += ` | 💤 ${dormantTrees} 棵休眠`;
    }
    return statusLines;
  }
}
