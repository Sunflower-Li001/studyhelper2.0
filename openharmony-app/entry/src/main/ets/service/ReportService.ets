export class ReportService {
  static buildSessionReport(taskName: string, focusedSeconds: number, distractedSeconds: number,
    awaySeconds: number, focusRate: number, rewardLevel: string): string {
    return `${taskName} | focus ${focusedSeconds}s | distract ${distractedSeconds}s | away ${awaySeconds}s | rate ${focusRate}% | ${rewardLevel}`;
  }
}
