import { connection } from '@kit.NetworkKit';

export class NetworkAddressService {
  static async getDefaultIpv4Address(): Promise<string> {
    const netHandle: connection.NetHandle = await connection.getDefaultNet();
    const properties: connection.ConnectionProperties = await connection.getConnectionProperties(netHandle);
    const addresses: connection.LinkAddress[] = properties.linkAddresses;

    for (let index = 0; index < addresses.length; index += 1) {
      const address: connection.NetAddress = addresses[index].address;
      if (NetworkAddressService.isUsableIpv4(address.address, address.family)) {
        return address.address;
      }
    }

    for (let index = 0; index < addresses.length; index += 1) {
      const address: connection.NetAddress = addresses[index].address;
      if (address.address.length > 0) {
        return address.address;
      }
    }

    return '';
  }

  static getServerIpText(ipAddress: string): string {
    if (ipAddress.length === 0) {
      return 'Server IP: unavailable';
    }
    return `Server IP: ${ipAddress}`;
  }

  private static isUsableIpv4(address: string, family: number | undefined): boolean {
    if (family !== 1 || address.length === 0) {
      return false;
    }
    if (address === '127.0.0.1' || address.startsWith('169.254.')) {
      return false;
    }
    return address.indexOf('.') > 0;
  }
}
