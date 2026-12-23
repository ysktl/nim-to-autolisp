# Windows 版のはじめかた

`autolispc.exe` は Windows（64 ビット）でそのまま動きます。Nim も podman も要りません。

## 1. 入手する

[Releases](https://github.com/ysktl/nim-to-autolisp/releases) に
`autolispc-<版>-windows-x64.zip` が公開されている場合はダウンロードします。
公開されていない場合は、Linux または WSL の Podman 環境で次の手順を実行し、
`dist/` にできた zip と .sha256 を使用します。

```sh
git clone https://github.com/ysktl/nim-to-autolisp.git
cd nim-to-autolisp
./dev windows
```

いずれの方法でも zip を好きな場所（例: `C:\tools`）に展開します。
展開したフォルダには、`autolispc.exe`、例の仕様（`examples\`）、JSON Schema（`schema\`）、仕様の書き方（`docs\agents\`）が入っています。

ダウンロードが壊れていないかは、ダウンロードまたはビルドした zip と対になる `.sha256` と比べて確かめられます。

```powershell
Get-FileHash .\autolispc-<版>-windows-x64.zip -Algorithm SHA256
```

## 2. 例を描く

展開したフォルダで PowerShell を開きます。

```powershell
.\autolispc.exe version
.\autolispc.exe validate examples\cover_plate_a3.json
.\autolispc.exe preview  examples\cover_plate_a3.json -o cover_plate.svg
.\autolispc.exe build    examples\cover_plate_a3.json -o cover_plate.lsp
```

`cover_plate.svg` をブラウザで開くと、図面のプレビューが見られます。
AutoCAD の新しい図面で `APPLOAD` から `cover_plate.lsp` を読み込み、`COVERPLATE` を実行すると描かれます。

## 3. 自分の部品を描く

`examples` の仕様をコピーして書き換え、`validate` と `preview` を繰り返します。
書き方は `docs\agents\drawing-spec.md`、エラーコードの一覧は `docs\agents\error-codes.md` にあります。
仕様を `examples` フォルダに置くと、先頭の `"$schema"` が効いて、VS Code などで入力の補完が出ます。

## 4. Claude Code から使う（MCP）

```powershell
claude mcp add autolisp -- C:\tools\autolispc-<版>-windows-x64\autolispc.exe mcp
```

あとは「100 × 60 の板に M8 の座ぐり穴 4 個、A4、1:1 で」のように頼むと、エージェントが仕様を書いて検証し、`.lsp` を出します。詳しくは `docs\mcp.md` を見てください。

## うまくいかないとき

- **「Windows によって PC が保護されました」と出る。** 署名のない exe なので SmartScreen が止めます。「詳細情報」→「実行」で動きます。気になる場合は `.sha256` で中身を確かめてください。
- **PowerShell で文字化けする。** `validate` の出力（JSON）は UTF-8 です。`-o` でファイルに書いた `.lsp` や SVG は化けません。画面の表示だけが気になる場合は、Windows Terminal を使うか `chcp 65001` を実行してください。
- 不具合は [Issue](https://github.com/ysktl/nim-to-autolisp/issues/new/choose) へ。`autolispc.exe version` の出力を添えてください。
