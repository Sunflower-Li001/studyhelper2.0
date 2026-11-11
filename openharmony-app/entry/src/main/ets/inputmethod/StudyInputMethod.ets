import { Want } from '@kit.AbilityKit';
import { InputMethodExtensionAbility, inputMethodEngine } from '@kit.IMEKit';

export default class StudyInputMethod extends InputMethodExtensionAbility {
  private panel: inputMethodEngine.Panel | null = null;
  private inputMethodAbility: inputMethodEngine.InputMethodAbility | null = null;

  onCreate(want: Want): void {
    this.inputMethodAbility = inputMethodEngine.getInputMethodAbility();
    if (this.inputMethodAbility === null) {
      return;
    }
    this.inputMethodAbility.on('inputStart', (keyboardController: inputMethodEngine.KeyboardController) => {
      this.onInputStart(keyboardController);
    });
    this.inputMethodAbility.on('keyboardShow', () => {
    });
    this.createKeyboardPanel();
  }

  private async createKeyboardPanel(): Promise<void> {
    if (this.inputMethodAbility === null) {
      return;
    }
    try {
      const panelInfo: inputMethodEngine.PanelInfo = {
        type: inputMethodEngine.PanelType.SOFT_KEYBOARD,
        flag: inputMethodEngine.PanelFlag.FLG_FIXED
      };
      this.panel = await this.inputMethodAbility.createPanel(this.context, panelInfo);
      if (this.panel !== null) {
        this.panel.resize(1080, 400);
        this.panel.setUiContent('pages/Index');
      }
    } catch (caught) {
    }
  }

  private onInputStart(_controller: inputMethodEngine.KeyboardController): void {
  }

  onDestroy(): void {
    if (this.inputMethodAbility !== null) {
      this.inputMethodAbility.off('inputStart');
      this.inputMethodAbility.off('keyboardShow');
      this.inputMethodAbility = null;
    }
    this.panel = null;
  }
}
