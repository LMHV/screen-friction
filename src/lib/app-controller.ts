import {
  createBridge,
  readRuntimeConfig,
  type BridgeResult,
  type FrictionBridge,
  type FrictionRuntimeConfig,
} from './bridge';
import { computeRemaining } from './timer';

export interface MountOptions {
  config?: FrictionRuntimeConfig;
  bridge?: FrictionBridge;
  now?: () => number;
  scheduleTick?: (cb: () => void) => number;
  cancelTick?: (id: number) => void;
}

export interface MountedScreenHandle {
  destroy(): void;
  tick(): void;
}

export function mountFrictionScreen(
  root: ParentNode,
  options: MountOptions = {},
): MountedScreenHandle {
  const config = options.config ?? readRuntimeConfig();
  const now = options.now ?? (() => Date.now());
  const scheduleTick =
    options.scheduleTick ?? ((cb: () => void) => window.setInterval(cb, 100));
  const cancelTick =
    options.cancelTick ?? ((id: number) => window.clearInterval(id));

  const screenEl = root.querySelector<HTMLElement>('[data-role="screen"]');
  const appLabelEl = root.querySelector<HTMLElement>('[data-role="app-label"]');
  const ticketAppEl = root.querySelector<HTMLElement>('[data-role="ticket-app"]');
  const statusTextEl = root.querySelector<HTMLElement>('[data-role="status-text"]');
  const countdownEl = root.querySelector<HTMLElement>('[data-role="countdown"]');
  const progressFillEl = root.querySelector<HTMLElement>('[data-role="progress-fill"]');
  const promptEl = root.querySelector<HTMLElement>('[data-role="prompt"]');
  const cancelBtn = root.querySelector<HTMLButtonElement>('[data-role="cancel-btn"]');
  const enterBtn = root.querySelector<HTMLButtonElement>('[data-role="enter-btn"]');
  const devBannerEl = root.querySelector<HTMLElement>('[data-role="dev-banner"]');
  const devMessageEl = root.querySelector<HTMLElement>('[data-role="dev-message"]');
  const devResetBtn = root.querySelector<HTMLButtonElement>('[data-role="dev-reset-btn"]');

  const showMockFeedback = (result: BridgeResult): void => {
    if (!devBannerEl || !devMessageEl) return;
    devBannerEl.hidden = false;
    devMessageEl.textContent = `Mock Scriptable → ${result.url}`;
  };

  const bridge: FrictionBridge =
    options.bridge ?? createBridge(undefined, showMockFeedback);

  const durationMs = config.holdSeconds * 1000;
  let startedAtMs = now();
  let isReady = false;
  let actionLocked = false;
  let timerId: number | null = null;

  const stopTicker = (): void => {
    if (timerId !== null) {
      cancelTick(timerId);
      timerId = null;
    }
  };

  const render = (): void => {
    const snapshot = computeRemaining(startedAtMs, now(), durationMs);
    isReady = snapshot.isReady;

    if (screenEl) {
      screenEl.dataset.state = isReady ? 'ready' : 'holding';
    }
    if (appLabelEl) {
      appLabelEl.textContent = isReady
        ? `${config.app.toUpperCase()} · PASE`
        : `${config.app.toUpperCase()} · PAUSA`;
    }
    if (ticketAppEl) {
      ticketAppEl.textContent = config.app;
    }
    if (statusTextEl) {
      statusTextEl.textContent = isReady
        ? `PASS · ${config.passMinutes} min`
        : `HOLD · ${config.holdSeconds} s`;
    }
    if (countdownEl) {
      countdownEl.textContent = String(snapshot.remainingSeconds).padStart(2, '0');
    }
    if (progressFillEl) {
      progressFillEl.style.transform = `scaleX(${snapshot.progress})`;
    }
    if (promptEl) {
      promptEl.textContent = isReady
        ? 'Listo. ¿Seguís queriendo entrar?'
        : `¿Realmente necesitás abrir ${config.app} ahora?`;
    }
    if (enterBtn) {
      enterBtn.disabled = !isReady;
      enterBtn.setAttribute('aria-disabled', String(!isReady));
      enterBtn.textContent = isReady
        ? `Entrar a ${config.app} (${config.passMinutes} min) →`
        : `Esperá ${snapshot.remainingSeconds}s para entrar`;
    }

    if (isReady) {
      stopTicker();
    }
  };

  const handleCancel = (): void => {
    if (actionLocked) return;
    if (bridge.isScriptable) {
      actionLocked = true;
    }
    const result = bridge.cancel(config.app);
    if (result.mode === 'mock') {
      showMockFeedback(result);
    }
  };

  const handleEnter = (): void => {
    if (!isReady || actionLocked) return;
    if (bridge.isScriptable) {
      actionLocked = true;
    }
    const result = bridge.enter(config.app, config.passMinutes);
    if (result.mode === 'mock') {
      showMockFeedback(result);
    }
  };

  const handleReset = (): void => {
    if (bridge.isScriptable) return;
    actionLocked = false;
    startedAtMs = now();
    if (devBannerEl) {
      devBannerEl.hidden = true;
    }
    stopTicker();
    render();
    if (!isReady) {
      timerId = scheduleTick(render);
    }
  };

  const handleVisibilityChange = (): void => {
    if (typeof document !== 'undefined' && document.visibilityState === 'visible') {
      render();
    }
  };

  cancelBtn?.addEventListener('click', handleCancel);
  enterBtn?.addEventListener('click', handleEnter);
  devResetBtn?.addEventListener('click', handleReset);
  if (typeof document !== 'undefined') {
    document.addEventListener('visibilitychange', handleVisibilityChange);
  }

  render();
  if (!isReady) {
    timerId = scheduleTick(render);
  }

  return {
    tick: render,
    destroy(): void {
      stopTicker();
      cancelBtn?.removeEventListener('click', handleCancel);
      enterBtn?.removeEventListener('click', handleEnter);
      devResetBtn?.removeEventListener('click', handleReset);
      if (typeof document !== 'undefined') {
        document.removeEventListener('visibilitychange', handleVisibilityChange);
      }
    },
  };
}
