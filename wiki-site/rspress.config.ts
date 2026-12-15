import * as path from 'node:path';
import { defineConfig } from '@rspress/core';

export default defineConfig({
  root: path.join(__dirname, 'docs'),
  // Served from https://ysktl.github.io/nim-to-autolisp/ (GitHub Pages project site).
  base: '/nim-to-autolisp/',
  title: 'nim-to-autolisp',
  // English is the default and has no URL prefix; Japanese lives under /ja/.
  lang: 'en',
  locales: [
    {
      lang: 'en',
      label: 'English',
      title: 'nim-to-autolisp',
      description:
        'A library that generates AutoLISP (.lsp) source from a typed Nim AST to automate drawing creation',
    },
    {
      lang: 'ja',
      label: '日本語',
      title: 'nim-to-autolisp',
      description:
        'Nim の型付き AST から AutoLISP (.lsp) ソースを生成し、図面作成を自動化するためのライブラリ',
    },
  ],
  icon: '/rspress-icon.png',
  logo: {
    light: '/rspress-light-logo.png',
    dark: '/rspress-dark-logo.png',
  },
  themeConfig: {
    lastUpdated: false,
  },
});
