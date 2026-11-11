export class PairingService {
  static normalizePairCode(pairCode: string): string {
    return pairCode.trim();
  }

  static isValidPairCode(pairCode: string): boolean {
    const normalizedCode: string = PairingService.normalizePairCode(pairCode);
    if (normalizedCode.length !== 4) {
      return false;
    }
    for (let index = 0; index < normalizedCode.length; index += 1) {
      const code: number = normalizedCode.charCodeAt(index);
      if (code < 48 || code > 57) {
        return false;
      }
    }
    return true;
  }

  static getPairingText(pairCode: string): string {
    if (PairingService.isValidPairCode(pairCode)) {
      return 'Pair code accepted';
    }
    return 'Pair code must be 4 digits';
  }
}
