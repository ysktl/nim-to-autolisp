---
pageType: home

hero:
  name: nim-to-autolisp
  text: AutoLISP part drawings from a JSON spec
  tagline: Describe a 2D mechanical part drawing as JSON, validate it, preview it as SVG, and generate a .lsp that draws it in AutoCAD
  actions:
    - theme: brand
      text: Getting Started
      link: /guide/getting-started
    - theme: alt
      text: Drawing specs
      link: /guide/drawing-spec
  image:
    src: /rspress-icon.png
    alt: nim-to-autolisp Logo
features:
  - title: One JSON spec per drawing
    details: Geometry, dimensions, hatches and blocks; holes, threads, keyways, surface symbols and geometric tolerances. You never write AutoLISP or Nim.
    icon: 📝
    link: /guide/drawing-spec
  - title: Diagnostics with locations and fix hints
    details: validate reports every problem at once, each with a path, a stable code, a message and a hint. The same spec always produces the same .lsp bytes.
    icon: 🔍
    link: /guide/cli
  - title: SVG preview before AutoCAD
    details: autolispc preview draws the spec as SVG, so you can check it against the requirements before loading anything in AutoCAD.
    icon: 🖼️
    link: /guide/cli
  - title: JIS sheet conventions
    details: Sheets A0-A4, title blocks, standard layers with JIS line types and thicknesses, paper text heights and recommended scales.
    icon: 📐
    link: /guide/drawing-spec#a-jis-drawing-sheet
  - title: CLI and MCP for people and AI agents
    details: autolispc validate / preview / build for the shell, and autolispc mcp for Claude Code, Codex and other MCP clients.
    icon: 🤖
    link: /guide/mcp
  - title: A typed Nim library underneath
    details: The JSON spec compiles to a typed Nim AST that rules out AutoLISP pitfalls (real notation, 32-bit integers, escaping, angle units). You can also use it directly from Nim.
    icon: 🛡️
    link: /guide/usage
---
