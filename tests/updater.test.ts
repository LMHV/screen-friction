import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import vm from 'node:vm';
import { describe, expect, it, vi } from 'vitest';

interface UpdaterRunResult {
  requestedUrls: string[];
  writtenFiles: Map<string, string>;
  alerts: Array<{ title: string; message: string }>;
  completedCount: number;
}

async function runUpdater(options: {
  responseBody?: string;
  statusCode?: number;
  throwError?: Error;
  iCloudDocumentsThrows?: boolean;
}): Promise<UpdaterRunResult> {
  const updaterPath = resolve(process.cwd(), 'scriptable/updater.js');
  const code = readFileSync(updaterPath, 'utf8');

  const requestedUrls: string[] = [];
  const writtenFiles = new Map<string, string>();
  const alerts: Array<{ title: string; message: string }> = [];
  let completedCount = 0;

  class MockRequest {
    url: string;
    response: { statusCode: number } = { statusCode: options.statusCode ?? 200 };

    constructor(url: string) {
      this.url = url;
      requestedUrls.push(url);
    }

    async loadString(): Promise<string> {
      if (options.throwError) throw options.throwError;
      return options.responseBody ?? '';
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
        throw new Error('iCloud Drive is not enabled');
      }
      return '/icloud/Scriptable';
    },
    joinPath: (...parts: string[]) => parts.join('/'),
    writeString: (p: string, content: string) => {
      writtenFiles.set(p, content);
    },
  };

  const localFs = {
    documentsDirectory: () => '/local/Scriptable',
    joinPath: (...parts: string[]) => parts.join('/'),
    writeString: (p: string, content: string) => {
      writtenFiles.set(p, content);
    },
  };

  const sandbox = {
    Request: MockRequest,
    Alert: MockAlert,
    FileManager: {
      iCloud: () => icloudFs,
      local: () => localFs,
    },
    Script: {
      complete: vi.fn(() => {
        completedCount += 1;
      }),
    },
    Date,
    Math,
    console,
  };

  await Promise.resolve(vm.runInNewContext(code, sandbox));

  return { requestedUrls, writtenFiles, alerts, completedCount };
}

describe('scriptable/updater.js', () => {
  it('fetches cache-busted raw GitHub URL, writes screen-friction.js, and shows confirmation alert', async () => {
    const validBundle =
      '// Variables used by Scriptable.\n// screen-friction (MVP v1)\nconsole.log("ok");';
    const result = await runUpdater({ responseBody: validBundle, statusCode: 200 });

    expect(result.requestedUrls).toHaveLength(1);
    expect(result.requestedUrls[0]).toMatch(
      /^https:\/\/raw\.githubusercontent\.com\/LMHV\/screen-friction\/main\/dist\/screen-friction\.js\?t=\d+$/,
    );
    expect(result.writtenFiles.get('/icloud/Scriptable/screen-friction.js')).toBe(validBundle);
    expect(result.alerts).toHaveLength(1);
    expect(result.alerts[0].title).toContain('Actualizado');
    expect(result.completedCount).toBe(1);
  });

  it('refuses to overwrite local script on 404 or invalid payload and shows error alert', async () => {
    const result404 = await runUpdater({ responseBody: '404: Not Found', statusCode: 404 });
    expect(result404.writtenFiles.size).toBe(0);
    expect(result404.alerts).toHaveLength(1);
    expect(result404.alerts[0].title).toContain('Error');
    expect(result404.completedCount).toBe(1);

    const resultEmpty = await runUpdater({ responseBody: '', statusCode: 200 });
    expect(resultEmpty.writtenFiles.size).toBe(0);
    expect(resultEmpty.alerts).toHaveLength(1);
    expect(resultEmpty.alerts[0].title).toContain('Error');
    expect(resultEmpty.completedCount).toBe(1);
  });

  it('falls back to local FileManager when iCloud documentsDirectory() throws', async () => {
    const validBundle =
      '// Variables used by Scriptable.\n// screen-friction (MVP v1)\nconsole.log("ok");';
    const result = await runUpdater({
      responseBody: validBundle,
      statusCode: 200,
      iCloudDocumentsThrows: true,
    });

    expect(result.writtenFiles.get('/local/Scriptable/screen-friction.js')).toBe(validBundle);
    expect(result.alerts).toHaveLength(1);
    expect(result.alerts[0].title).toContain('Actualizado');
    expect(result.completedCount).toBe(1);
  });
});
