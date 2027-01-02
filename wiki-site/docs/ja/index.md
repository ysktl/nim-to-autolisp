---
pageType: home

hero:
  name: nim-to-autolisp
  text: JSON の図面仕様から AutoLISP の部品図を
  tagline: 2D の機械部品図を JSON で書き、検証して SVG でプレビューし、AutoCAD で描く .lsp を生成します
  actions:
    - theme: brand
      text: はじめに
      link: /ja/guide/getting-started
    - theme: alt
      text: 図面仕様の書き方
      link: /ja/guide/drawing-spec
  image:
    src: /rspress-icon.png
    alt: nim-to-autolisp Logo
features:
  - title: 図面 1 枚を JSON 1 つで
    details: 図形・寸法・ハッチ・ブロック、穴・ねじ・キー溝・表面性状・幾何公差。AutoLISP も Nim も書きません。
    icon: 📝
    link: /ja/guide/drawing-spec
  - title: 場所と直し方つきの診断
    details: validate は問題を一度に全件返します。各件に path、変わらない code、message、hint がつきます。同じ仕様からは常に同じバイト列の .lsp ができます。
    icon: 🔍
    link: /ja/guide/cli
  - title: AutoCAD の前に SVG で確認
    details: autolispc preview で仕様を SVG に描き、AutoCAD に読み込む前に要求と照らし合わせられます。
    icon: 🖼️
    link: /ja/guide/cli
  - title: JIS の図面の約束ごと
    details: A0〜A4 の用紙、表題欄、JIS の線種・太さを持つ標準画層、用紙上の文字高さ、推奨尺度。
    icon: 📐
    link: /ja/guide/drawing-spec#jis-の図面用紙
  - title: 人と AI エージェントのための CLI と MCP
    details: シェルからは autolispc validate / preview / build、Claude Code や Codex などの MCP クライアントからは autolispc mcp。
    icon: 🤖
    link: /ja/guide/mcp
  - title: 土台は型付きの Nim ライブラリ
    details: JSON 仕様は型付きの Nim AST に変換され、実数表記・32 ビット整数・エスケープ・角度の単位といった AutoLISP の落とし穴を防ぎます。Nim から直接使うこともできます。
    icon: 🛡️
    link: /ja/guide/usage
---
