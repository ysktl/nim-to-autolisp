# 課題を作るスクリプト（ホスト側の Python）

課題 21〜50 と日本語の項目リファレンスを作り直すためのスクリプトです。本体（Nim）は使わず、`autolispc` を外から呼びます。

| スクリプト | 何をするか |
| --- | --- |
| `build_tasks.py AUTOLISPC OUTDIR` | 課題 21〜40（`tasks_a`〜`tasks_d`、`extra_checks`）を `OUTDIR/tasks/` に書き、検証・採点・2 回のビルド・プレビューで確かめる |
| `tighten_21_40.py TASKS MUTATION_REPORT` | 21〜40 に「警告 0 件」と、取り除き試験で気づかれなかった線の判定を足す |
| `tasks_41_50.py TASKS` | 課題 41〜50 を書く（判定の値は Python で計算し、ツールの読み戻しとは独立） |
| `mutate.py AUTOLISPC TASKS` | 模範仕様から図形を 1 つずつ取り除いて採点し、どの判定も気づかない図形を JSON で出す |
| `schema_ref.py SCHEMA OUT` | スキーマから `docs/agents/drawing-spec-ja.md` を作る。日本語の説明がない項目があると止まる |

21〜40 を作り直すときは、`build_tasks.py` → `mutate.py` → `tighten_21_40.py` の順に流します（`build_tasks.py` は判定を書き直すため）。
