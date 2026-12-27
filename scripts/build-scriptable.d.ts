export function inlineHtmlAssets(html: string, webDir: string): string;
export function renderScriptableBundle(
  template: string,
  html: string,
  meta?: { builtAt?: string },
): string;
export function buildScriptable(options?: {
  webDir?: string;
  templatePath?: string;
  outPath?: string;
}): {
  outPath: string;
  bytes: number;
  html: string;
};
