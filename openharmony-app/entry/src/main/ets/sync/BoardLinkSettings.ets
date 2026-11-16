export interface BoardLinkConfig {
  mode: string;
  device: string;
  baud: number;
  pairCode: string;
  enabled: boolean;
  revision: number;
}

export class BoardLinkSettings {
  private static client: BoardLinkConfig = { mode: 'tcp', device: '/dev/ttyS3', baud: 115200, pairCode: '4286', enabled: false, revision: 0 };
  private static server: BoardLinkConfig = { mode: 'tcp', device: '/dev/ttyS3', baud: 115200, pairCode: '4286', enabled: false, revision: 0 };
  private static clientStatus: string = '尚未打开串口';
  private static serverStatus: string = '尚未打开串口';
  static get(role: string): BoardLinkConfig {
    const c: BoardLinkConfig = role === 'server' ? BoardLinkSettings.server : BoardLinkSettings.client;
    return { mode: c.mode, device: c.device, baud: c.baud, pairCode: c.pairCode, enabled: c.enabled, revision: c.revision };
  }
  static save(role: string, mode: string, device: string, baud: number, pairCode: string, enabled: boolean): void {
    if (role !== 'client' && role !== 'server') { throw new Error('连接角色不正确'); }
    if (mode !== 'uart' && mode !== 'tcp') { throw new Error('连接方式不正确'); }
    if (!/^\d{4}$/.test(pairCode)) { throw new Error('两端需要填写相同的四位配对码'); }
    if (mode === 'uart' && enabled && (!/^\/dev\/[^\s\x00]+$/.test(device) || device.length > 255
        || ![9600, 19200, 38400, 57600, 115200, 230400, 460800, 921600].includes(baud))) {
      throw new Error('请填写实际串口设备路径，并选择受支持的波特率');
    }
    const c: BoardLinkConfig = { mode, device, baud, pairCode, enabled, revision: BoardLinkSettings.get(role).revision + 1 };
    if (role === 'server') { BoardLinkSettings.server = c; } else { BoardLinkSettings.client = c; }
  }
  static status(role: string): string { return role === 'server' ? BoardLinkSettings.serverStatus : BoardLinkSettings.clientStatus; }
  static setStatus(role: string, text: string): void {
    if (role === 'server') { BoardLinkSettings.serverStatus = text; } else { BoardLinkSettings.clientStatus = text; }
  }
}
