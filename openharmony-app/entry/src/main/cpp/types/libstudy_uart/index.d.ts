export function openUart(device: string, baudRate: number): boolean;
export function closeUart(): void;
export function writeData(data: Uint8Array): number;
export function readData(): Uint8Array;
