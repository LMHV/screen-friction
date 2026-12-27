export const DEFAULT_HOLD_SECONDS = 10;

export interface CountdownSnapshot {
  remainingMs: number;
  remainingSeconds: number;
  progress: number;
  isReady: boolean;
}

export function computeRemaining(
  startedAtMs: number,
  nowMs: number,
  durationMs: number,
): CountdownSnapshot {
  const safeDuration = Math.max(0, durationMs);
  const elapsed = Math.min(safeDuration, Math.max(0, nowMs - startedAtMs));
  const remainingMs = safeDuration - elapsed;
  const remainingSeconds = Math.ceil(remainingMs / 1000);
  const progress = safeDuration > 0 ? Number((elapsed / safeDuration).toFixed(4)) : 1;

  return {
    remainingMs,
    remainingSeconds,
    progress,
    isReady: remainingMs <= 0,
  };
}
