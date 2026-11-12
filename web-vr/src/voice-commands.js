// Bias the local decoder toward this product's vocabulary; retain negation and unknown words.
const devicePhrases=['打开','开启','启动','关闭','关掉','停止'].flatMap(action=>['风扇','通风 风扇','补 光 灯','灯光','照明','水泵','盆栽 养护 水泵','学习 补光','桌面 通风','桌面 风扇'].map(device=>`${action} ${device}`));
const otherPhrases=['播报 环境','当前 环境','现在 温度','查看 环境','播报 状态','设备 状态','恢复 自动 控制','恢复 自动','停止 语音','退出 语音','退出 虚拟 现实'];
export const voiceGrammar=JSON.stringify([...devicePhrases,...devicePhrases.map(p=>'不要 '+p),...devicePhrases.map(p=>'别 '+p),...devicePhrases.map(p=>'不用 '+p),...otherPhrases,...[...devicePhrases,...otherPhrases].flatMap(p=>['小 智 '+p,'小 云 '+p]),'[unk]']);

/** Only a complete, unambiguous single command may reach the existing controller. */
export function parseVoiceCommand(text) {
  if (typeof text !== 'string' || text.length > 80) return null;
  const command=text.replace(/[\s，。！？、,.!?：:]/g,'').replace(/^(?:小智|鸿芯|小云|小芸|云联|云连)(?:同学)?/,'').replace(/^(?:请|帮我)/,'').replace(/(?:一下|吧)$/,'');
  const simple={'播报环境':'environment','当前环境':'environment','现在温度':'environment','查看环境':'environment','播报状态':'status','设备状态':'status','恢复自动控制':'auto','恢复自动':'auto','停止语音':'stop','退出语音':'stop','退出VR':'exit','退出vr':'exit','退出虚拟现实':'exit'};
  if (simple[command]) return {kind:simple[command]};
  const match=/^(打开|开启|启动|关闭|关掉|停止)(风扇|通风风扇|桌面风扇|桌面通风|补光灯|补光照明|学习补光|照明|灯光|水泵|灌溉水泵|盆栽养护水泵)$/.exec(command);
  if (!match) return null;
  return {kind:'device',device:(match[2].includes('风扇')||match[2]==='桌面通风')?'fan':match[2].includes('水泵')?'pump':'led',action:['打开','开启','启动'].includes(match[1])};
}
