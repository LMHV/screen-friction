import { describe, expect, it, vi } from 'vitest';
import { buildFrictionUrl, createBridge, readRuntimeConfig } from '../src/lib/bridge';

describe('bridge', () => {
  it('builds encoded friction:// URLs for enter and cancel', () => {
    expect(buildFrictionUrl({ type: 'enter', app: 'Binance', minutes: 5 }))
      .toBe('friction://enter?app=Binance&minutes=5');
    expect(buildFrictionUrl({ type: 'enter', app: 'Apple Music', minutes: 10 }))
      .toBe('friction://enter?app=Apple%20Music&minutes=10');
    expect(buildFrictionUrl({ type: 'cancel', app: 'Binance' }))
      .toBe('friction://cancel?app=Binance');
  });

  it('reads config from window.__SCREEN_FRICTION__ or URL query params with safe defaults', () => {
    const mockWin = {
      location: { search: '?app=Instagram&hold=3&pass=7' },
    } as unknown as Window;
    expect(readRuntimeConfig(mockWin)).toEqual({
      app: 'Instagram',
      holdSeconds: 3,
      passMinutes: 7,
      isScriptable: false,
    });

    const scriptableWin = {
      __SCREEN_FRICTION__: { app: 'Binance', holdSeconds: 10, passMinutes: 5, isScriptable: true },
      location: { search: '' },
    } as unknown as Window;
    expect(readRuntimeConfig(scriptableWin)).toEqual({
      app: 'Binance',
      holdSeconds: 10,
      passMinutes: 5,
      isScriptable: true,
    });

    const defaultWin = {
      location: { search: '' },
    } as unknown as Window;
    expect(readRuntimeConfig(defaultWin)).toEqual({
      app: 'Binance',
      holdSeconds: 10,
      passMinutes: 5,
      isScriptable: false,
    });

    const emptyParamWin = {
      location: { search: '?app=&hold=&pass=' },
    } as unknown as Window;
    expect(readRuntimeConfig(emptyParamWin)).toEqual({
      app: 'Binance',
      holdSeconds: 10,
      passMinutes: 5,
      isScriptable: false,
    });

    const clampedWin = {
      location: { search: '?app=../bad&hold=0&pass=999' },
    } as unknown as Window;
    expect(readRuntimeConfig(clampedWin)).toEqual({
      app: 'bad',
      holdSeconds: 1,
      passMinutes: 120,
      isScriptable: false,
    });
  });

  it('uses mock callback in browser mode and navigates location in Scriptable mode', () => {
    const onMock = vi.fn();
    const browserWin = { location: { href: 'http://localhost:4321/' } } as unknown as Window;
    const mockBridge = createBridge(browserWin, onMock);
    const res = mockBridge.enter('Binance', 5);
    expect(res.mode).toBe('mock');
    expect(onMock).toHaveBeenCalledWith(res);
    expect(browserWin.location.href).toBe('http://localhost:4321/');

    const scriptableWin = {
      __SCREEN_FRICTION__: { isScriptable: true },
      location: { href: 'about:blank' },
    } as unknown as Window;
    const nativeBridge = createBridge(scriptableWin);
    const nativeRes = nativeBridge.cancel('Binance');
    expect(nativeRes.mode).toBe('scriptable');
    expect(scriptableWin.location.href).toBe('friction://cancel?app=Binance');
  });
});
