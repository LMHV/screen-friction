import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, isAbsolute, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);
const ROOT_DIR = resolve(__dirname, '..');

function isExternalUrl(url) {
  return /^(?:https?:)?\/\//i.test(url) || url.startsWith('data:');
}

function resolveLocalAsset(webDir, assetHref) {
  const cleanHref = assetHref.split('?')[0].split('#')[0];
  const relative = cleanHref.startsWith('/') ? cleanHref.slice(1) : cleanHref;
  const fullPath = resolve(webDir, relative);
  if (!existsSync(fullPath)) {
    throw new Error(`Referenced local asset not found: ${assetHref} (${fullPath})`);
  }
  return fullPath;
}

function escapeInlineScript(code) {
  return code.replace(/<\/script/gi, '<\\/script');
}

function escapeInlineStyle(css) {
  return css.replace(/<\/style/gi, '<\\/style');
}

function wrapClassicScriptIfSafe(code) {
  const trimmed = code.replace(/\s*export\s*\{\s*\}\s*;?\s*$/, '').trim();
  const hasModuleSyntax = /(?:^|[\n;])\s*(?:import|export)\s+/.test(trimmed);
  const safe = escapeInlineScript(trimmed);
  if (hasModuleSyntax) {
    return `<script type="module">${safe}</script>`;
  }
  return `<script>(function(){"use strict";${safe}})();</script>`;
}

export function inlineHtmlAssets(html, webDir) {
  let output = html;

  // Inline local <link rel="stylesheet" href="...">
  output = output.replace(
    /<link\b[^>]*rel=["']stylesheet["'][^>]*href=["']([^"']+)["'][^>]*\/?>|<link\b[^>]*href=["']([^"']+)["'][^>]*rel=["']stylesheet["'][^>]*\/?>/gi,
    (match, hrefA, hrefB) => {
      const href = hrefA || hrefB;
      if (!href || isExternalUrl(href)) return match;
      const assetPath = resolveLocalAsset(webDir, href);
      const css = readFileSync(assetPath, 'utf8');
      return `<style>${escapeInlineStyle(css)}</style>`;
    },
  );

  // Inline local <script ... src="..."></script>
  output = output.replace(
    /<script\b[^>]*\bsrc=["']([^"']+)["'][^>]*>\s*<\/script>/gi,
    (match, src) => {
      if (!src || isExternalUrl(src)) return match;
      const assetPath = resolveLocalAsset(webDir, src);
      const js = readFileSync(assetPath, 'utf8');
      return wrapClassicScriptIfSafe(js);
    },
  );

  // Convert inline <script type="module">...</script> to classic IIFE when module syntax is absent
  output = output.replace(
    /<script\b[^>]*\btype=["']module["'][^>]*>([\s\S]*?)<\/script>/gi,
    (_match, body) => wrapClassicScriptIfSafe(body),
  );

  // Verify no un-inlined stylesheets or external script sources remain
  if (/<link\b[^>]*rel=["']stylesheet["']/i.test(output)) {
    throw new Error('Un-inlined stylesheet <link> detected in bundled HTML');
  }
  if (/<script\b[^>]*\bsrc=/i.test(output)) {
    throw new Error('Un-inlined external <script src=...> detected in bundled HTML');
  }

  return output;
}

function serializeJsString(value) {
  return JSON.stringify(value)
    .replace(/\u2028/g, '\\u2028')
    .replace(/\u2029/g, '\\u2029');
}

export function renderScriptableBundle(template, html, meta = {}) {
  const builtAt = meta.builtAt ?? new Date().toISOString();
  if (!template.includes('__EMBEDDED_HTML__')) {
    throw new Error('Wrapper template is missing __EMBEDDED_HTML__ placeholder');
  }

  return template
    .replace('__BUILT_AT__', () => serializeJsString(builtAt))
    .replace('__EMBEDDED_HTML__', () => serializeJsString(html));
}

export function buildScriptable(options = {}) {
  const webDir = options.webDir
    ? isAbsolute(options.webDir)
      ? options.webDir
      : resolve(ROOT_DIR, options.webDir)
    : join(ROOT_DIR, 'dist-web');
  const templatePath = options.templatePath
    ? resolve(ROOT_DIR, options.templatePath)
    : join(ROOT_DIR, 'src', 'scriptable', 'wrapper.template.js');
  const outPath = options.outPath
    ? isAbsolute(options.outPath)
      ? options.outPath
      : resolve(ROOT_DIR, options.outPath)
    : join(ROOT_DIR, 'dist', 'screen-friction.js');

  const indexPath = join(webDir, 'index.html');
  if (!existsSync(indexPath)) {
    throw new Error(`Astro build output missing: ${indexPath}. Run "pnpm build:web" first.`);
  }

  const rawHtml = readFileSync(indexPath, 'utf8');
  const inlinedHtml = inlineHtmlAssets(rawHtml, webDir);
  const template = readFileSync(templatePath, 'utf8');
  const bundle = renderScriptableBundle(template, inlinedHtml);

  mkdirSync(dirname(outPath), { recursive: true });
  writeFileSync(outPath, bundle, 'utf8');

  return {
    outPath,
    bytes: Buffer.byteLength(bundle, 'utf8'),
    html: inlinedHtml,
  };
}

if (process.argv[1] && resolve(process.argv[1]) === __filename) {
  const result = buildScriptable();
  const kb = (result.bytes / 1024).toFixed(2);
  console.log(`[build-scriptable] Wrote ${result.outPath} (${kb} KB)`);
}
