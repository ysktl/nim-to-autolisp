---
pageType: home

hero:
  name: nim-to-autolisp
  text: 型付き Nim AST で AutoLISP を生成
  tagline: 括弧を手で数える代わりに、Nim コンパイラとスマートコンストラクタで安全な .lsp ソースを出力するライブラリ
  actions:
    - theme: brand
      text: はじめかた
      link: /guide/getting-started
    - theme: alt
      text: モジュール一覧
      link: /modules/overview
  image:
    src: /rspress-icon.png
    alt: nim-to-autolisp Logo
features:
  - title: AutoLISP 固有の罠を型と検査で遮断
    details: 32 ビット整数範囲、実数の小数点表記と指数表記、文字列エスケープ、シンボル文字種を Nim 側で保証します。
    icon: 🛡️
    link: /modules/sexp
  - title: 角度単位をコンパイル時に強制
    details: Degrees と Radians を distinct 型で分離。entmake が要求するラジアンへの変換漏れをコンパイルエラーで防ぎます。
    icon: 📐
    link: /modules/geom
  - title: DXF 必須コードを備えた図形モデル
    details: LINE、CIRCLE、ARC、LWPOLYLINE、TEXT、MTEXT、POINT、INSERT、LAYER の必須グループコードやサブクラスマーカを内部テーブルで自動付与します。
    icon: 🏗️
    link: /modules/entities
  - title: 出力 .lsp の再読込チェッカー
    details: sexpcheck と ./dev check (tools/lspcheck.nim) により、生成された .lsp を AutoCAD 互換の字句・構文ルールで事前検証できます。
    icon: 🔍
    link: /modules/sexpcheck
  - title: Podman ベースの再現可能な環境
    details: ホストに Nim を導入せず、./dev スクリプト経由で Nim 2.4.0 コンテナ上のテスト・サンプル実行・チェックを完結できます。
    icon: 📦
    link: /guide/getting-started
  - title: 柔軟なエスケープハッチ
    details: モデル化していない数百の AutoLISP 組み込み関数へも call() と raw() でシームレスにアクセスできます。
    icon: 🔌
    link: /guide/usage
---
