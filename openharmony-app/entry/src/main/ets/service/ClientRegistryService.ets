export class ClientRegistryService {
  static nextClientCount(currentCount: number, accepted: boolean): number {
    if (!accepted) {
      return currentCount;
    }
    return currentCount + 1;
  }
}
