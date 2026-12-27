// @vitest-environment jsdom
import { describe, expect, it, vi } from 'vitest';
import { mountFrictionScreen } from '../src/lib/app-controller';
import type { BridgeResult, FrictionBridge, FrictionRuntimeConfig } from '../src/lib/bridge';

function createScreenFixture(): HTMLElement {
  const wrapper = document.createElement('div');
  wrapper.innerHTML = `
    <main data-role="screen" data-state="holding">
      <p data-role="app-label">BINANCE · PAUSA</p>
      <section>
        <div data-role="status-badge">
          <span data-role="status-text">HOLD · 10 s</span>
        </div>
        <div data-role="countdown">10</div>
        <div data-role="progress-fill"></div>
        <p data-role="prompt"></p>
        <button type="button" data-role="cancel-btn">No entrar</button>
      </section>
      <button type="button" data-role="enter-btn" disabled>Esperá 10s para entrar</button>
      <aside data-role="dev-banner" hidden>
        <span data-role="dev-message"></span>
        <button type="button" data-role="dev-reset-btn">Reiniciar</button>
      </aside>
    </main>
  `;
  return wrapper;
}

function makeFakeBridge(isScriptable: boolean): {
  bridge: FrictionBridge;
  enterSpy: ReturnType<typeof vi.fn>;
  cancelSpy: ReturnType<typeof vi.fn>;
} {
  const enterSpy = vi.fn((app: string, minutes: number): BridgeResult => ({
    mode: isScriptable ? 'scriptable' : 'mock',
    url: `friction://enter?app=${encodeURIComponent(app)}&minutes=${minutes}`,
    action: { type: 'enter', app, minutes },
  }));
  const cancelSpy = vi.fn((app: string): BridgeResult => ({
    mode: isScriptable ? 'scriptable' : 'mock',
    url: `friction://cancel?app=${encodeURIComponent(app)}`,
    action: { type: 'cancel', app },
  }));

  return {
    bridge: {
      isScriptable,
      enter: enterSpy,
      cancel: cancelSpy,
    },
    enterSpy,
    cancelSpy,
  };
}

describe('mountFrictionScreen', () => {
  it('renders holding state and blocks enter clicks until countdown finishes', () => {
    const root = createScreenFixture();
    const { bridge, enterSpy } = makeFakeBridge(true);
    const config: FrictionRuntimeConfig = {
      app: 'Binance',
      holdSeconds: 10,
      passMinutes: 5,
      isScriptable: true,
    };
    const now = 10_000;

    const handle = mountFrictionScreen(root, {
      config,
      bridge,
      now: () => now,
      scheduleTick: () => 1,
      cancelTick: () => {},
    });

    const screen = root.querySelector<HTMLElement>('[data-role="screen"]')!;
    const statusText = root.querySelector<HTMLElement>('[data-role="status-text"]')!;
    const countdown = root.querySelector<HTMLElement>('[data-role="countdown"]')!;
    const enterBtn = root.querySelector<HTMLButtonElement>('[data-role="enter-btn"]')!;
    const cancelBtn = root.querySelector<HTMLButtonElement>('[data-role="cancel-btn"]')!;

    expect(screen.dataset.state).toBe('holding');
    expect(statusText.textContent).toBe('HOLD · 10 s');
    expect(countdown.textContent).toBe('10');
    expect(enterBtn.disabled).toBe(true);
    expect(cancelBtn.disabled).toBe(false);

    // Even if someone removes disabled in DOM or clicks early, bridge.enter must not fire
    enterBtn.disabled = false;
    enterBtn.click();
    expect(enterSpy).not.toHaveBeenCalled();

    handle.destroy();
  });

  it('invokes bridge.cancel at most once on rapid double click in Scriptable mode', () => {
    const root = createScreenFixture();
    const { bridge, cancelSpy } = makeFakeBridge(true);
    const handle = mountFrictionScreen(root, {
      config: { app: 'Binance', holdSeconds: 10, passMinutes: 5, isScriptable: true },
      bridge,
      now: () => 5000,
      scheduleTick: () => 1,
      cancelTick: () => {},
    });

    const cancelBtn = root.querySelector<HTMLButtonElement>('[data-role="cancel-btn"]')!;
    cancelBtn.click();
    cancelBtn.click();

    expect(cancelSpy).toHaveBeenCalledTimes(1);
    expect(cancelSpy).toHaveBeenCalledWith('Binance');

    handle.destroy();
  });

  it('transitions to ready after 10s and invokes bridge.enter once on click', () => {
    const root = createScreenFixture();
    const { bridge, enterSpy } = makeFakeBridge(true);
    let currentMs = 1000;

    const handle = mountFrictionScreen(root, {
      config: { app: 'Binance', holdSeconds: 10, passMinutes: 5, isScriptable: true },
      bridge,
      now: () => currentMs,
      scheduleTick: () => 1,
      cancelTick: () => {},
    });

    currentMs = 4500;
    handle.tick();
    expect(root.querySelector('[data-role="countdown"]')?.textContent).toBe('07');

    currentMs = 11_000;
    handle.tick();

    const screen = root.querySelector<HTMLElement>('[data-role="screen"]')!;
    const statusText = root.querySelector<HTMLElement>('[data-role="status-text"]')!;
    const countdown = root.querySelector<HTMLElement>('[data-role="countdown"]')!;
    const prompt = root.querySelector<HTMLElement>('[data-role="prompt"]')!;
    const enterBtn = root.querySelector<HTMLButtonElement>('[data-role="enter-btn"]')!;

    expect(screen.dataset.state).toBe('ready');
    expect(statusText.textContent).toBe('PASS · 5 min');
    expect(countdown.textContent).toBe('00');
    expect(prompt.textContent).toBe('Listo. ¿Seguís queriendo entrar?');
    expect(enterBtn.disabled).toBe(false);
    expect(enterBtn.textContent).toBe('Entrar a Binance (5 min) →');

    enterBtn.click();
    enterBtn.click();
    expect(enterSpy).toHaveBeenCalledTimes(1);
    expect(enterSpy).toHaveBeenCalledWith('Binance', 5);

    handle.destroy();
  });

  it('surfaces intercepted mock URL feedback in dev banner when running in browser', () => {
    const root = createScreenFixture();
    const { bridge, cancelSpy } = makeFakeBridge(false);
    let currentMs = 1000;

    const handle = mountFrictionScreen(root, {
      config: { app: 'Binance', holdSeconds: 10, passMinutes: 5, isScriptable: false },
      bridge,
      now: () => currentMs,
      scheduleTick: () => 1,
      cancelTick: () => {},
    });

    const cancelBtn = root.querySelector<HTMLButtonElement>('[data-role="cancel-btn"]')!;
    const banner = root.querySelector<HTMLElement>('[data-role="dev-banner"]')!;
    const devMessage = root.querySelector<HTMLElement>('[data-role="dev-message"]')!;

    cancelBtn.click();

    expect(cancelSpy).toHaveBeenCalledWith('Binance');
    expect(banner.hidden).toBe(false);
    expect(devMessage.textContent).toContain('friction://cancel?app=Binance');

    // Reset button restarts countdown cleanly in mock dev mode
    currentMs = 12_000;
    handle.tick();
    expect(root.querySelector<HTMLElement>('[data-role="screen"]')!.dataset.state).toBe('ready');
    root.querySelector<HTMLButtonElement>('[data-role="dev-reset-btn"]')!.click();
    expect(root.querySelector<HTMLElement>('[data-role="screen"]')!.dataset.state).toBe('holding');
    expect(root.querySelector('[data-role="countdown"]')?.textContent).toBe('10');

    handle.destroy();
  });
});
