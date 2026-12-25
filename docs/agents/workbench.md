# ローカル製図ワークベンチ（任意・実験的）

固定フォームを既定とし、OpenUI 1.4.2のモデルなしfixtureを任意で表示できる。
**モデルAPI・OAuthをブラウザへ渡す経路はない。** Freehand/Codex利用は別の
[サブスク専用CLI](../../evals/backends/README.md)だけを使う。UIから任意shell/MCP/CADを実行しない。

## 開始と終了

Linux x86_64 / WSL2、podman、ホストPython 3.10+、ビルド時だけNode 22.12+が必要。

```sh
./dev cli version
cd integrations/openui
npm ci --ignore-scripts
npm run build
cd ../..
python3 -m integrations.workbench
```

端末に表示された `http://127.0.0.1:<port>/#session=...` を開く。
URLのセッション文字列は秘密。人に送信せず、ログやGitへ加えない。ブラウザ読込後は履歴URLから除去し、
メモリ内だけで保持する。終了は端末でCtrl+C。再起動では別セッションとなり、承認を引き継がない。

## 操作

1. 確定要求・DrawingSpec JSON・未確定事項を入力し「新しい版として保存」。初期値は公開合成課題01。
2. 「検証」「プレビュー生成」。エラー・警告・差分を読む。
3. 寸法/穴数、位置/尺度/画層、単位/未確定事項、警告を**人が独立に照合**して確認を記録する。
   合成課題01モードではserver所有checksで独立gradeも行い、不一致を拒否する。
   自由仕様には自動要求採点がなく、人の独立レビューが必要。validate成功を要求一致としない。
4. 同じ版の画像を目視できたときだけチェックし「この版を明示承認」。承認tokenは5分。
5. 「承認版のLSPを生成」→「LSPをダウンロード」。AutoCADの新規図面での実行は別の人の判断。

公差・材質・設計値を勝手に確定しない。未確定事項が残れば承認不可。
編集は新revisionとし、保存前の古い画像・遅い応答・旧tokenを新しい版の緑表示に使わない。
保存中に編集しても、完了した保存の親revisionだけを保持し、編集前の応答を現在版の結果には使わない。
編集時には旧画像を取り除き、画像の読込成功を確認するまで目視確認・承認はできない。
画像取得・表示に失敗した場合は未確認のまま、別の操作が成功しても画像エラーを隠さない。
編集中に完了したダウンロードも破棄する。表示できないSVGは未確認。プレビューのJIS適合・実機動作・製造安全性は保証しない。

## 境界

- loopback bind、Host/Origin/Sec-Fetch-SiteとセッションBearerを検査。CORS開放なし、CSRF相当のcross-site操作を拒否。
- 固定actionだけ。任意URL/path/output_path/shellは受け付けず、成果物はserver生成IDで解決。
- 1 MiB body、strict UTF-8 JSON（重複キー/非有限値/深さ超過拒否）、固定CLI argv、子プロセス上限は共通runnerを再利用。
- serverは意図的に単一スレッド。revision操作を排他し、確認/生成の二重操作は同版に対してidempotent。
- 要求/spec/binary/ログ/artifactのhashを毎操作照合。改変・欠落で旧承認を失効。manifestに秘密tokenを保存しない。
- SVGはtag/attribute/local-fragment-referenceのallowlist検査後、**元のcompiler bytesのまま**画像として配信。
  script/event/style/foreignObject/外部参照/DOCTYPE/ENTITYを拒否。生HTMLとして挿入しない。
- CSP、nosniff、no-referrer、no-store、frame-ancestors none。同じセッションだけが成果物を取得可能。
- 生成UIが実行・警告・承認ボタンを隠せないよう、状態と操作を固定shellに置く。
  OpenUIライブラリはplain text確認パネルだけで、toolProvider/任意HTML/URL/承認actionは公開しない。
- OpenUIエラー時は固定フォームを維持する。固定フォームが既定で、モデル生成UIは採用しない。

保存先は `out/workbench/<session-id>/`（0700、gitignored）。ブラウザは単一タブで使う。
同一OSユーザーによるファイル改変攻撃や、一般公開のマルチユーザー認証基盤を防ぐサービスではない。
企業図面をモデルへ送らない。外部にbind/proxy公開しない。保存期限と削除は利用者が管理する。

## 配布用bundle（ローカル作成のみ）

```sh
scripts/package-workbench.sh
# ビルド済みの検証対象をそのまま束ねる場合
scripts/package-workbench.sh --no-build
```

`dist/autolisp-workbench-0.1.0-linux-x64.tar.gz` とSHA-256を作る。公開/Release/uploadはしない。
展開後はPython 3.10+で `./start.sh`。Node/Nim/モデル認証はruntimeに不要。
Linux/WSLのx86_64のみ。ほかのLinux libc、Windows native、macOSは未確認。
既存Windows autolispcの配布とは別物であり、今回のbundleをWindows対応と呼ばない。

bundleには固定CLI・Python source・frontend assets・public checks/要求・schema・licenseをallowlistで格納する。
auth.json、OAuth token、API key、private run、.git、node_modules本体は含めない。
同じ入力では同じtar.gzを生成し、ファイルごとのhash manifestと第三者LICENSE/NOTICEを添付する。
作成scriptはarchiveを一時領域で検査してから `dist/` に置く。`--no-build` でも
直接依存のLICENSEがなければ停止し、既存archiveを置き換えない。CIは2回の作成結果をbytes比較する。

信頼したcheckoutから、取得したarchiveを**展開・実行せず**検査する場合:

```sh
python3 -m integrations.workbench.verify_bundle dist/autolisp-workbench-0.1.0-linux-x64.tar.gz
(cd dist && sha256sum -c autolisp-workbench-0.1.0-linux-x64.tar.gz.sha256)
```

検査はmanifestの全件hash/ファイル集合、必須runtime/全課題/直接依存LICENSE、内容allowlist、
canonical path、リンク/特殊file禁止、所有者/権限、圧縮128 MiB・展開256 MiB・4096 member上限を確認する。
成功はexit 0と `ok=true`、失敗はexit 1と `ok=false`（usageエラーは2）。
検査器はarchiveの中身を実行しないが、検査器自体は信頼した版を使う。
hashは同一性であり、manifestを含めて差し替えられた配布元の真正性や人の承認の保証ではない。入手元を確認する。

## 開発・検証

```sh
./dev agent-test
cd integrations/openui
npm run build
npx playwright install chromium    # 初回だけ。CIでは --with-deps
npm test
npm audit --audit-level=high
```

実Chrome/Chromiumでの通常フロー、同版LSP bytes、誤穴位置、遅延応答、悪意ある注記、
保存中の編集後の再保存、遅れた失敗診断、旧画像の除去、画像読込待ち・表示失敗、
編集後の遅延ダウンロード破棄、承認失効通知後のtoken破棄も含む10件を実行する。
keyboard操作・axe WCAG A/AA自動検査を行う。人のscreen reader試用・実CAD・利用者の完成時間比較は別で未確認。
モデル生成UIの速度改善を未計測のまま主張しない。

段階別の採否と実測結果は[0013](../design/0013-local-workbench-and-adoption.md)。P4のモデル生成UIは採用せず、固定フォームを維持する。

配布bundleはruntime用であり、設計文書中のNim source/作例等のrepository相対参照を調べる場合はリポジトリのcheckoutを使う。全開発環境の複製ではない。
