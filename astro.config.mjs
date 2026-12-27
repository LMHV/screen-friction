import { defineConfig } from 'astro/config';

export default defineConfig({
  output: 'static',
  outDir: './dist-web',
  build: {
    inlineStylesheets: 'always',
  },
  vite: {
    build: {
      rollupOptions: {
        output: {
          inlineDynamicImports: true,
        },
      },
    },
  },
});
