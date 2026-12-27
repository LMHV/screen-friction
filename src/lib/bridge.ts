import { DEFAULT_PASS_MINUTES, sanitizeAppName } from './pass';
import { DEFAULT_HOLD_SECONDS } from './timer';

export interface FrictionRuntimeConfig {
  app: string;
  holdSeconds: number;
  passMinutes: number;
  isScriptable: boolean;
}

export type FrictionAction =
  | { type: 'enter'; app: string; minutes: number }
  | { type: 'cancel'; app: string };

export interface BridgeResult {
  mode: 'scriptable' | 'mock';
  url: string;
  action: FrictionAction;
}

export interface FrictionBridge {
  readonly isScriptable: boolean;
  enter(app: string, minutes: number): BridgeResult;
  cancel(app: string): BridgeResult;
}

declare global {
  interface Window {
    __SCREEN_FRICTION__?: Partial<FrictionRuntimeConfig>;
  }
}

function clampInteger(value: unknown, fallback: number, min: number, max: number): number {
  if (value === null || value === undefined) return fallback;
  if (typeof value === 'string' && value.trim() === '') return fallback;
  const num = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(num)) return fallback;
  return Math.min(max, Math.max(min, Math.round(num)));
}

export function readRuntimeConfig(win?: Window): FrictionRuntimeConfig {
  const target = win ?? (typeof window !== 'undefined' ? window : undefined);
  const injected = target?.__SCREEN_FRICTION__;
  const search = target?.location?.search ?? '';
  const params = new URLSearchParams(search);

  const rawApp = injected?.app ?? params.get('app');
  const rawHold = injected?.holdSeconds ?? params.get('hold');
  const rawPass = injected?.passMinutes ?? params.get('pass');

  return {
    app: sanitizeAppName(rawApp),
    holdSeconds: clampInteger(rawHold, DEFAULT_HOLD_SECONDS, 1, 120),
    passMinutes: clampInteger(rawPass, DEFAULT_PASS_MINUTES, 1, 120),
    isScriptable: Boolean(injected?.isScriptable),
  };
}

export function buildFrictionUrl(action: FrictionAction): string {
  const encodedApp = encodeURIComponent(sanitizeAppName(action.app));
  if (action.type === 'enter') {
    const minutes = clampInteger(action.minutes, DEFAULT_PASS_MINUTES, 1, 120);
    return `friction://enter?app=${encodedApp}&minutes=${minutes}`;
  }
  return `friction://cancel?app=${encodedApp}`;
}

export function createBridge(
  win?: Window,
  onMockAction?: (result: BridgeResult) => void,
): FrictionBridge {
  const target = win ?? (typeof window !== 'undefined' ? window : undefined);
  const isScriptable = Boolean(target?.__SCREEN_FRICTION__?.isScriptable);

  function dispatch(action: FrictionAction): BridgeResult {
    const url = buildFrictionUrl(action);
    const result: BridgeResult = {
      mode: isScriptable ? 'scriptable' : 'mock',
      url,
      action,
    };

    if (isScriptable && target?.location) {
      target.location.href = url;
    } else if (onMockAction) {
      onMockAction(result);
    }

    return result;
  }

  return {
    isScriptable,
    enter(app: string, minutes: number): BridgeResult {
      return dispatch({ type: 'enter', app: sanitizeAppName(app), minutes });
    },
    cancel(app: string): BridgeResult {
      return dispatch({ type: 'cancel', app: sanitizeAppName(app) });
    },
  };
}
