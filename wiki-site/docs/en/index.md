---
pageType: home

hero:
  name: nim-to-autolisp
  text: Generate AutoLISP from a typed Nim AST
  tagline: A library that emits safe .lsp source through the Nim compiler and smart constructors, instead of counting parentheses by hand
  actions:
    - theme: brand
      text: Getting Started
      link: /guide/getting-started
    - theme: alt
      text: Modules
      link: /modules/overview
  image:
    src: /rspress-icon.png
    alt: nim-to-autolisp Logo
features:
  - title: AutoLISP pitfalls blocked by types and checks
    details: The 32-bit integer range, decimal points and exponent notation in reals, string escaping, and symbol character classes are all guaranteed on the Nim side.
    icon: 🛡️
    link: /modules/sexp
  - title: Angle units enforced at compile time
    details: Degrees and Radians are separate distinct types. A missing conversion to the radians entmake expects is a compile error.
    icon: 📐
    link: /modules/geom
  - title: Entity model with the required DXF codes
    details: Required group codes and subclass markers for LINE, CIRCLE, ARC, LWPOLYLINE, TEXT, MTEXT, POINT, INSERT and LAYER are added automatically from an internal table.
    icon: 🏗️
    link: /modules/entities
  - title: A checker that re-reads the output .lsp
    details: sexpcheck and ./dev check (tools/lspcheck.nim) validate the generated .lsp against AutoCAD-compatible lexical and syntax rules before you load it.
    icon: 🔍
    link: /modules/sexpcheck
  - title: Reproducible Podman environment
    details: Without installing Nim on the host, ./dev runs tests, examples and checks inside a Nim 2.4.0 container.
    icon: 📦
    link: /guide/getting-started
  - title: Flexible escape hatches
    details: The hundreds of AutoLISP built-ins that are not modeled stay reachable through call() and raw().
    icon: 🔌
    link: /guide/usage
---
