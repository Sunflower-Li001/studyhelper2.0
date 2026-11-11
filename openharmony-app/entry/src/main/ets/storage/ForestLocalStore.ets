import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { ForestSnapshot } from '../model/ForestSnapshot';
import { ForestStoreCodec } from './ForestStoreCodec';

export class ForestLocalStore {
  private static open(context: common.UIAbilityContext): preferences.Preferences {
    const options: preferences.Options = { name: 'study_forest' };
    return preferences.getPreferencesSync(context, options);
  }

  static load(context: common.UIAbilityContext): ForestSnapshot | null {
    try {
      const value: preferences.ValueType = ForestLocalStore.open(context).getSync('snapshot', '');
      return typeof value === 'string' ? ForestStoreCodec.decode(value as string) : null;
    } catch (_error) { return null; }
  }

  static async save(context: common.UIAbilityContext, snapshotText: string): Promise<boolean> {
    try {
      if (ForestStoreCodec.decode(snapshotText) === null) { return false; }
      const store: preferences.Preferences = ForestLocalStore.open(context);
      store.putSync('snapshot', snapshotText);
      await store.flush();
      return true;
    } catch (_error) { return false; }
  }
}
