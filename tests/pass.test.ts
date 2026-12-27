import { describe, expect, it } from 'vitest';
import {
  DEFAULT_APP_NAME,
  DEFAULT_PASS_MINUTES,
  computePassExpiry,
  formatPassTimestamp,
  sanitizeAppName,
  toPassFileStem,
} from '../src/lib/pass';

describe('pass helpers', () => {
  it('sanitizes empty, whitespace, and dangerous app names safely', () => {
    expect(sanitizeAppName(undefined)).toBe('Binance');
    expect(sanitizeAppName(null)).toBe('Binance');
    expect(sanitizeAppName('   ')).toBe(DEFAULT_APP_NAME);
    expect(sanitizeAppName('  Binance  ')).toBe('Binance');
    expect(sanitizeAppName('../etc/passwd')).toBe('etcpasswd');
    expect(sanitizeAppName('Apple Music')).toBe('Apple Music');
    expect(sanitizeAppName('A'.repeat(60))).toBe('A'.repeat(40));
  });

  it('produces safe single-segment file stems', () => {
    expect(toPassFileStem('Binance')).toBe('Binance');
    expect(toPassFileStem('Apple Music')).toBe('Apple-Music');
    expect(toPassFileStem('../..')).toBe('Binance');
    expect(toPassFileStem('---')).toBe('Binance');
  });

  it('formats local yyyyMMddHHmmss timestamps and adds pass minutes', () => {
    const base = new Date(2026, 11, 27, 13, 45, 9);
    expect(formatPassTimestamp(base)).toBe('20261227134509');
    expect(computePassExpiry(base)).toBe('20261227135009');
    expect(DEFAULT_PASS_MINUTES).toBe(5);
    expect(computePassExpiry(new Date(2026, 11, 27, 23, 58, 0), 5)).toBe('20261228000300');
  });
});
