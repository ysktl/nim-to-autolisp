import * as path from 'node:path';
import { defineConfig } from '@rspress/core';

export default defineConfig({
  root: path.join(__dirname, 'docs'),
  lang: 'ja',
  title: 'nim-to-autolisp',
  description:
    'Nim の型付き AST から AutoLISP (.lsp) ソースを生成し、図面作成を自動化するためのライブラリ',
  icon: '/rspress-icon.png',
  logo: {
    light: '/rspress-light-logo.png',
    dark: '/rspress-dark-logo.png',
  },
  themeConfig: {
    lastUpdated: false,
    searchPlaceholderText: 'ドキュメントを検索',
  },
});
