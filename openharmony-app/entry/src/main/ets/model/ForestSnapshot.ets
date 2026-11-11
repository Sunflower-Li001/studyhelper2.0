import { ForestState } from './ForestState';
import { TreeRecord } from './TreeRecord';

export interface ForestSnapshot {
  forestState: ForestState;
  records: TreeRecord[];
  updatedAt: number;
}
