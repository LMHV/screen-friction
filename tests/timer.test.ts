import { describe, expect, it } from 'vitest';
import { DEFAULT_HOLD_SECONDS, computeRemaining } from '../src/lib/timer';

describe('computeRemaining', () => {
  it('starts at full duration and progresses monotonically to ready', () => {
    expect(DEFAULT_HOLD_SECONDS).toBe(10);
    expect(computeRemaining(1000, 1000, 10_000)).toEqual({
      remainingMs: 10_000,
      remainingSeconds: 10,
      progress: 0,
      isReady: false,
    });
    expect(computeRemaining(1000, 4200, 10_000)).toEqual({
      remainingMs: 6_800,
      remainingSeconds: 7,
      progress: 0.32,
      isReady: false,
    });
    expect(computeRemaining(1000, 11_000, 10_000)).toEqual({
      remainingMs: 0,
      remainingSeconds: 0,
      progress: 1,
      isReady: true,
    });
  });

  it('clamps negative clock jumps and overshoots safely', () => {
    expect(computeRemaining(5000, 4000, 10_000)).toEqual({
      remainingMs: 10_000,
      remainingSeconds: 10,
      progress: 0,
      isReady: false,
    });
    expect(computeRemaining(1000, 99_000, 10_000)).toEqual({
      remainingMs: 0,
      remainingSeconds: 0,
      progress: 1,
      isReady: true,
    });
  });
});
