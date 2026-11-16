export function openUart(device: string, baudRate: number): boolean;
export function closeUart(): void;
/** Returns the actual number of bytes accepted; 0 means retry later. */
export function writeData(data: Uint8Array): number;
/** Nonblocking read, up to 4096 bytes. */
export function readData(): Uint8Array;
