import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import {
  buildScriptable,
  inlineHtmlAssets,
  renderScriptableBundle,
} from '../scripts/build-scriptable.mjs';

describe('build-scriptable', () => {
  it('inlines local stylesheet and script assets and escapes closing script tags', () => {
    const dir = mkdtempSync(join(tmpdir(), 'sf-inline-'));
    try {
      mkdirSync(join(dir, '_astro'), { recursive: true });
      writeFileSync(join(dir, '_astro', 'app.css'), 'body{color:#EAE8DF;}');
      writeFileSync(
        join(dir, '_astro', 'app.js'),
        'const marker = "</script><script>alert(1)</script>"; console.log(marker);',
      );

      const html = `<!doctype html><html><head><link rel="stylesheet" href="/_astro/app.css"></head><body><script type="module" src="/_astro/app.js"></script></body></html>`;
      const inlined = inlineHtmlAssets(html, dir);

      expect(inlined).toContain('<style>body{color:#EAE8DF;}</style>');
      expect(inlined).not.toContain('<link rel="stylesheet"');
      expect(inlined).not.toContain('src="/_astro/app.js"');
      expect(inlined).toContain('<\\/script>');
      expect(inlined).not.toContain('</script><script>alert(1)');
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });

  it('throws when a referenced local asset file is missing', () => {
    const dir = mkdtempSync(join(tmpdir(), 'sf-missing-'));
    try {
      const html = `<html><head><link rel="stylesheet" href="/_astro/missing.css"></head><body></body></html>`;
      expect(() => inlineHtmlAssets(html, dir)).toThrow(/missing\.css/);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });

  it('safely serializes hostile HTML characters into valid JS bundle', () => {
    const template = `const EMBEDDED_HTML = __EMBEDDED_HTML__;\nconst BUILT_AT = __BUILT_AT__;\nreturn EMBEDDED_HTML;`;
    const hostileHtml = "<!doctype html><script>const x = `hi ${1+1}`; const y = '</script>';</script>\u2028\u2029";
    const output = renderScriptableBundle(template, hostileHtml, {
      builtAt: '2026-12-27T14:00:00Z',
    });

    // Must parse cleanly and evaluate back to exact original HTML
    const evaluator = new Function(output);
    expect(evaluator()).toBe(hostileHtml);
  });

  it('builds dist/screen-friction.js cleanly from dist-web/ under 50 KB with zero external refs', () => {
    const outDir = mkdtempSync(join(tmpdir(), 'sf-out-'));
    try {
      const outPath = join(outDir, 'screen-friction.js');
      const result = buildScriptable({ outPath });

      expect(result.bytes).toBeGreaterThan(1000);
      expect(result.bytes).toBeLessThan(50_000);
      expect(result.html).not.toMatch(/<link[^>]+rel=["']stylesheet["']/i);
      expect(result.html).not.toMatch(/<script[^>]+src=/i);

      const content = readFileSync(outPath, 'utf8');
      expect(content.startsWith('// Variables used by Scriptable.')).toBe(true);
      // Verify syntactic validity as a classic JS script
      expect(() => new Function(content)).not.toThrow();
    } finally {
      rmSync(outDir, { recursive: true, force: true });
    }
  });
});
