export const DEFAULT_PASS_MINUTES = 5;
export const DEFAULT_APP_NAME = 'Binance';

const MAX_APP_NAME_LENGTH = 40;

export function sanitizeAppName(raw?: string | null): string {
  if (!raw) return DEFAULT_APP_NAME;
  const cleaned = raw
    .replace(/[^A-Za-z0-9 _-]/g, '')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, MAX_APP_NAME_LENGTH)
    .trim();

  return cleaned.length > 0 ? cleaned : DEFAULT_APP_NAME;
}

export function toPassFileStem(appName: string): string {
  const sanitized = sanitizeAppName(appName);
  const stem = sanitized
    .replace(/\s+/g, '-')
    .replace(/^-+|-+$/g, '');

  return stem.length > 0 ? stem : DEFAULT_APP_NAME;
}

function pad2(value: number): string {
  return String(value).padStart(2, '0');
}

export function formatPassTimestamp(date: Date): string {
  const year = String(date.getFullYear()).padStart(4, '0');
  const month = pad2(date.getMonth() + 1);
  const day = pad2(date.getDate());
  const hours = pad2(date.getHours());
  const minutes = pad2(date.getMinutes());
  const seconds = pad2(date.getSeconds());
  return `${year}${month}${day}${hours}${minutes}${seconds}`;
}

export function computePassExpiry(
  now: Date,
  minutes: number = DEFAULT_PASS_MINUTES,
): string {
  const clampedMinutes = Math.max(1, Math.round(minutes));
  const expiry = new Date(now.getTime() + clampedMinutes * 60_000);
  return formatPassTimestamp(expiry);
}
