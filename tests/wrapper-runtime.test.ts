import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import vm from 'node:vm';
import { describe, expect, it, vi } from 'vitest';
import { renderScriptableBundle } from '../scripts/build-scriptable.mjs';

interface MockScriptableHarness {
  loadedHtml: string | null;
  presentFullscreen: boolean | null;
  writtenFiles: Map<string, string>;
  createdDirs: string[];
  openedUrls: string[];
  alerts: Array<{ title: string; message: string }>;
  completedCount: number;
  triggerRequest(url: string): boolean;
  resolvePresent(): void;
  runPromise: Promise<unknown>;
}

function runWrapperInSandbox(options: {
  queryParameters?: Record<string, string>;
  shortcutParameter?: unknown;
  nowDate?: Date;
  iCloudDocumentsThrows?: boolean;
  writeThrows?: boolean;
} = {}): MockScriptableHarness {
  const templatePath = resolve(process.cwd(), 'src/scriptable/wrapper.template.js');
  const template = readFileSync(templatePath, 'utf8');
  const sampleHtml = '<!doctype html><html><head><title>Test</title></head><body>OK</body></html>';
  const bundle = renderScriptableBundle(template, sampleHtml, {
    builtAt: '2026-12-27T14:00:00Z',
  });

  const writtenFiles = new Map<string, string>();
  const createdDirs: string[] = [];
  const openedUrls: string[] = [];
  const alerts: Array<{ title: string; message: string }> = [];
  let loadedHtml: string | null = null;
  let presentFullscreen: boolean | null = null;
  let completedCount = 0;
  let requestHandler: ((req: { url: string }) => boolean) | null = null;
  let resolvePresentFn: (() => void) | null = null;

  const fixedNow = options.nowDate ?? new Date(2026, 11, 27, 14, 0, 0);

  class FakeDate extends Date {
    constructor(...dateArgs: unknown[]) {
      if (dateArgs.length === 0) {
        super(fixedNow.getTime());
      } else {
        // @ts-expect-error forwarded Date constructor args
        super(...dateArgs);
      }
    }
    static override now(): number {
      return fixedNow.getTime();
    }
  }

  class MockWebView {
    set shouldAllowRequest(fn: (req: { url: string }) => boolean) {
      requestHandler = fn;
    }
    async loadHTML(html: string): Promise<void> {
      loadedHtml = html;
    }
    present(fullscreen?: boolean): Promise<void> {
      presentFullscreen = Boolean(fullscreen);
      return new Promise<void>((res) => {
        resolvePresentFn = res;
      });
    }
  }

  class MockAlert {
    title = '';
    message = '';
    addAction(): void {}
    async present(): Promise<number> {
      alerts.push({ title: this.title, message: this.message });
      return 0;
    }
  }

  const icloudFs = {
    documentsDirectory: () => {
      if (options.iCloudDocumentsThrows) {
        throw new Error('iCloud Drive disabled');
      }
      return '/icloud/Scriptable';
    },
    joinPath: (...parts: string[]) => parts.join('/'),
    fileExists: (p: string) => createdDirs.includes(p) || writtenFiles.has(p),
    createDirectory: (p: string) => {
      createdDirs.push(p);
    },
    writeString: (p: string, content: string) => {
      if (options.writeThrows) {
        throw new Error('Disk full');
      }
      writtenFiles.set(p, content);
    },
  };

  const localFs = {
    documentsDirectory: () => '/local/Scriptable',
    joinPath: (...parts: string[]) => parts.join('/'),
    fileExists: (p: string) => createdDirs.includes(p) || writtenFiles.has(p),
    createDirectory: (p: string) => {
      createdDirs.push(p);
    },
    writeString: (p: string, content: string) => {
      writtenFiles.set(p, content);
    },
  };

  // Deliberately omit URL and URLSearchParams to mirror Scriptable's bare JSContext
  const sandbox = {
    Date: FakeDate,
    WebView: MockWebView,
    Alert: MockAlert,
    FileManager: {
      iCloud: () => icloudFs,
      local: () => localFs,
    },
    Safari: {
      open: vi.fn((url: string) => {
        openedUrls.push(url);
      }),
    },
    Script: {
      complete: vi.fn(() => {
        completedCount += 1;
      }),
    },
    args: {
      queryParameters: options.queryParameters ?? {},
      shortcutParameter: options.shortcutParameter ?? null,
    },
    console,
  };

  const runPromise = Promise.resolve(vm.runInNewContext(bundle, sandbox));

  return {
    get loadedHtml() {
      return loadedHtml;
    },
    get presentFullscreen() {
      return presentFullscreen;
    },
    writtenFiles,
    createdDirs,
    openedUrls,
    alerts,
    get completedCount() {
      return completedCount;
    },
    triggerRequest(url: string) {
      if (!requestHandler) throw new Error('shouldAllowRequest was not registered');
      return requestHandler({ url });
    },
    resolvePresent() {
      resolvePresentFn?.();
    },
    runPromise,
  };
}

async function flushMicrotasks(): Promise<void> {
  await new Promise((r) => setTimeout(r, 0));
}

describe('Scriptable wrapper runtime', () => {
  it('injects sanitized runtime config and presents fullscreen WebView', async () => {
    const harness = runWrapperInSandbox({
      queryParameters: { app: '../evil' },
    });
    await flushMicrotasks();

    expect(harness.presentFullscreen).toBe(true);
    expect(harness.loadedHtml).toContain('window.__SCREEN_FRICTION__=');
    expect(harness.loadedHtml).toContain('"app":"evil"');
    expect(harness.loadedHtml).toContain('"holdSeconds":10');
    expect(harness.loadedHtml).toContain('"passMinutes":5');
    expect(harness.loadedHtml).toContain('"isScriptable":true');

    harness.resolvePresent();
    await harness.runPromise;
  });

  it('writes yyyyMMddHHmmss pass and opens ScreenFrictionReturn once on enter', async () => {
    const harness = runWrapperInSandbox({
      queryParameters: { app: 'Binance' },
      nowDate: new Date(2026, 11, 27, 14, 10, 5),
    });
    await flushMicrotasks();

    const allowedFirst = harness.triggerRequest('friction://enter?app=Binance&minutes=5');
    const allowedSecond = harness.triggerRequest('friction://enter?app=Binance&minutes=5');

    expect(allowedFirst).toBe(false);
    expect(allowedSecond).toBe(false);
    expect(harness.writtenFiles.get('/icloud/Scriptable/screen-friction/passes/Binance.txt'))
      .toBe('20261227141505');
    expect(harness.openedUrls).toEqual([
      'shortcuts://run-shortcut?name=ScreenFrictionReturn&input=text&text=enter%3ABinance',
    ]);

    // Later resolution of present() must NOT double-trigger cancel
    harness.resolvePresent();
    await harness.runPromise;
    expect(harness.openedUrls).toHaveLength(1);
    expect(harness.completedCount).toBe(1);
  });

  it('routes friction://cancel to ScreenFrictionReturn without writing a pass', async () => {
    const harness = runWrapperInSandbox({
      queryParameters: { app: 'Binance' },
    });
    await flushMicrotasks();

    const allowed = harness.triggerRequest('friction://cancel?app=Binance');
    expect(allowed).toBe(false);
    expect(harness.writtenFiles.size).toBe(0);
    expect(harness.openedUrls).toEqual([
      'shortcuts://run-shortcut?name=ScreenFrictionReturn&input=text&text=cancel',
    ]);

    harness.resolvePresent();
    await harness.runPromise;
    expect(harness.openedUrls).toHaveLength(1);
    expect(harness.completedCount).toBe(1);
  });

  it('routes manual WebView dismissal to cancel and never writes a pass', async () => {
    const harness = runWrapperInSandbox({});
    await flushMicrotasks();

    harness.resolvePresent();
    await harness.runPromise;

    expect(harness.writtenFiles.size).toBe(0);
    expect(harness.openedUrls).toEqual([
      'shortcuts://run-shortcut?name=ScreenFrictionReturn&input=text&text=cancel',
    ]);
    expect(harness.completedCount).toBe(1);
  });

  it('refuses silent local fallback when iCloud is disabled, alerts user, and exits cleanly to cancel', async () => {
    const harness = runWrapperInSandbox({
      queryParameters: { app: 'Binance' },
      iCloudDocumentsThrows: true,
    });
    await flushMicrotasks();

    const allowed = harness.triggerRequest('friction://enter?app=Binance&minutes=5');
    expect(allowed).toBe(false);
    await flushMicrotasks();

    expect(harness.writtenFiles.size).toBe(0);
    expect(harness.alerts).toHaveLength(1);
    expect(harness.alerts[0].message).toContain('iCloud');
    expect(harness.openedUrls).toEqual([
      'shortcuts://run-shortcut?name=ScreenFrictionReturn&input=text&text=cancel',
    ]);

    harness.resolvePresent();
    await harness.runPromise;
    expect(harness.openedUrls).toHaveLength(1);
    expect(harness.completedCount).toBe(1);
  });

  it('alerts user and routes to cancel instead of stranding when pass write throws', async () => {
    const harness = runWrapperInSandbox({
      queryParameters: { app: 'Binance' },
      writeThrows: true,
    });
    await flushMicrotasks();

    const allowed = harness.triggerRequest('friction://enter?app=Binance&minutes=5');
    expect(allowed).toBe(false);
    await flushMicrotasks();

    expect(harness.writtenFiles.size).toBe(0);
    expect(harness.alerts).toHaveLength(1);
    expect(harness.openedUrls).toEqual([
      'shortcuts://run-shortcut?name=ScreenFrictionReturn&input=text&text=cancel',
    ]);

    harness.resolvePresent();
    await harness.runPromise;
    expect(harness.openedUrls).toHaveLength(1);
    expect(harness.completedCount).toBe(1);
  });
});
