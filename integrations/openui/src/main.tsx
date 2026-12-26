import React, { useEffect, useRef, useState } from "react";
import { createRoot } from "react-dom/client";
import {
  createLibrary,
  defineComponent,
  Renderer,
} from "@openuidev/react-lang";
import { z } from "zod/v4";
import initialSpec from "../../../evals/tasks/01-base-plate/reference.json";
import initialRequirements from "../../../evals/tasks/01-base-plate/prompt.md?raw";
import "./style.css";

type Artifact = { artifactId: string; sha256: string; revisionId: string };
type Diagnostic = { code: string; path: string; message: string; hint: string };
type Revision = {
  revisionId: string;
  specSha256: string;
  state: string;
  cliSha256: string;
  validation: {
    ok: boolean;
    errors: Diagnostic[];
    warnings: Diagnostic[];
  } | null;
  preview: Artifact | null;
  build: Artifact | null;
  independentReview: unknown;
  humanApproval: string;
  confirmationToken?: string;
  diff?: string;
};
class ApiError extends Error {
  constructor(
    message: string,
    readonly revision?: Revision,
  ) {
    super(message);
  }
}
type Preview = Artifact & { url: string; generation: number };
const reviewKeys = ["dimensions", "positions", "units", "warnings"] as const;
const labels = {
  dimensions: "寸法・穴数を要求と照合した",
  positions: "中心位置・尺度・画層を照合した",
  units: "単位と未確定条件を確認した",
  warnings: "警告・差分・診断を確認した",
};
const InfoPanel = defineComponent({
  name: "InfoPanel",
  description:
    "Displays bounded plain-text questions; never grants execution or approval.",
  props: z.object({
    title: z.string().max(200),
    items: z.array(z.string().max(500)).max(20),
  }),
  component: ({ props }) => (
    <section aria-label="OpenUI 確認項目">
      <h3>{props.title}</h3>
      <ul>
        {props.items.map((item, i) => (
          <li key={i}>{item}</li>
        ))}
      </ul>
    </section>
  ),
});
const library = createLibrary({ components: [InfoPanel], root: "InfoPanel" });
const fixture =
  'root = InfoPanel("不足条件を残さず確認", ["寸法・穴数と中心位置", "単位・尺度・画層", "公差・材質を勝手に補わない"])';
class Boundary extends React.Component<
  { children: React.ReactNode },
  { failed: boolean }
> {
  state = { failed: false };
  static getDerivedStateFromError() {
    return { failed: true };
  }
  render() {
    return this.state.failed ? (
      <p role="alert">
        OpenUIを表示できません。固定フォームを利用してください。
      </p>
    ) : (
      this.props.children
    );
  }
}
function App() {
  const [token] = useState(
    () => new URLSearchParams(location.hash.slice(1)).get("session") || "",
  );
  useEffect(() => {
    history.replaceState(null, "", location.pathname);
  }, []);
  const [spec, setSpec] = useState(JSON.stringify(initialSpec, null, 2));
  const [requirements, setRequirements] = useState(initialRequirements);
  const [questions, setQuestions] = useState("");
  const [task, setTask] = useState<string | null>("01-base-plate");
  const [revision, setRevision] = useState<Revision | null>(null);
  const [dirty, setDirty] = useState(true),
    [busy, setBusy] = useState(false),
    [error, setError] = useState("");
  const [checks, setChecks] = useState<Record<string, boolean>>({}),
    [confirmed, setConfirmed] = useState(false);
  const [preview, setPreview] = useState<Preview | null>(null);
  const [loadedPreview, setLoadedPreview] = useState("");
  const [previewError, setPreviewError] = useState("");
  const [useOpenUI, setOpenUI] = useState(false),
    [uiError, setUIError] = useState(false);
  const epoch = useRef(0);
  // A completed save advances the server head even if its input was edited
  // while the response was in flight. Never reuse that result as current UI.
  const parentRevision = useRef<string | null>(null);
  function edit() {
    epoch.current++;
    setDirty(true);
    setChecks({});
    setConfirmed(false);
    setPreview(null);
    setLoadedPreview("");
    setPreviewError("");
    setError("");
  }
  async function api(action: string, data: Record<string, unknown>) {
    const response = await fetch("/api/action", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: "Bearer " + token,
      },
      body: JSON.stringify({ action, ...data }),
    });
    const result = await response.json();
    if (!response.ok) {
      throw new ApiError(result.error || "処理に失敗しました", result.revision);
    }
    return result as Revision;
  }
  async function perform(action: string) {
    if (busy) return;
    setBusy(true);
    setError("");
    const generation = epoch.current;
    try {
      const result =
        action === "create"
          ? await api(action, {
              specJson: spec,
              requirements,
              parentRevision: parentRevision.current,
              unresolved: questions
                .split("\n")
                .map((s) => s.trim())
                .filter(Boolean),
              checksTask: task,
            })
          : await api(action, {
              revision: revision?.revisionId,
              expectedSpecHash: revision?.specSha256,
              ...(action === "review" ? { checks } : {}),
              ...(action === "approve"
                ? { confirmed, previewSha256: revision?.preview?.sha256 }
                : {}),
              ...(action === "build"
                ? { confirmationToken: revision?.confirmationToken }
                : {}),
            });
      if (action === "create") parentRevision.current = result.revisionId;
      if (generation !== epoch.current) return;
      // Keep the confirmation secret only in memory, not in URLs or storage.
      setRevision((old) => ({
        ...result,
        confirmationToken:
          result.humanApproval === "approved_same_revision"
            ? result.confirmationToken ||
              (old?.revisionId === result.revisionId
                ? old.confirmationToken
                : undefined)
            : undefined,
      }));
      if (action === "create") {
        setDirty(false);
        setChecks({});
        setConfirmed(false);
      }
    } catch (exc) {
      if (action === "create" && exc instanceof ApiError && exc.revision)
        parentRevision.current = exc.revision.revisionId;
      if (generation === epoch.current) {
        if (exc instanceof ApiError && exc.revision) setRevision(exc.revision);
        setError(String(exc));
      }
    } finally {
      setBusy(false);
    }
  }
  useEffect(() => {
    setPreview(null);
    setLoadedPreview("");
    setPreviewError("");
    const artifact = revision?.preview;
    if (dirty || !artifact) return;
    const generation = epoch.current;
    const controller = new AbortController();
    let url = "";
    fetch("/api/artifacts/" + artifact.artifactId, {
      headers: { Authorization: "Bearer " + token },
      signal: controller.signal,
    })
      .then((r) => {
        if (!r.ok) throw new Error("プレビューを取得できません");
        return r.blob();
      })
      .then((blob) => {
        if (controller.signal.aborted || generation !== epoch.current) return;
        url = URL.createObjectURL(blob);
        setPreview({ ...artifact, url, generation });
      })
      .catch((e) => {
        if (!controller.signal.aborted && generation === epoch.current)
          setPreviewError(String(e));
      });
    return () => {
      controller.abort();
      if (url) URL.revokeObjectURL(url);
    };
  }, [revision?.preview?.artifactId, dirty, token]);
  async function download() {
    if (dirty || !revision?.build) return;
    const generation = epoch.current;
    try {
      const r = await fetch("/api/artifacts/" + revision.build.artifactId, {
        headers: { Authorization: "Bearer " + token },
      });
      if (!r.ok) throw new Error("ダウンロードできません");
      const blob = await r.blob();
      if (generation !== epoch.current) return;
      const url = URL.createObjectURL(blob);
      const a = document.createElement("a");
      a.href = url;
      a.download = "drawing.lsp";
      a.click();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
    } catch (e) {
      if (generation === epoch.current) setError(String(e));
    }
  }
  const visiblePreview =
    !dirty &&
    preview?.revisionId === revision?.revisionId &&
    preview?.artifactId === revision?.preview?.artifactId
      ? preview
      : null;
  const previewReady = !!visiblePreview && loadedPreview === visiblePreview.url;
  const disabled = busy || dirty || !revision;
  const reviewed = !!revision?.independentReview;
  return (
    <main>
      <header>
        <h1>DrawingSpec 製図ワークベンチ</h1>
        <p>
          ローカル限定・同版確認。JIS適合、製造可能性、AutoCAD実機動作の保証ではありません。
        </p>
        <p className="status" role="status">
          状態: {dirty ? "未保存・旧版は未確認" : revision?.state || "未作成"}{" "}
          ／ revision: {revision?.revisionId || "なし"}
        </p>
        <p className="hash">spec SHA-256: {revision?.specSha256 || "なし"}</p>
      </header>
      {!token && (
        <p role="alert">
          起動時に表示されたセッション付きURLから開いてください。
        </p>
      )}
      {error && (
        <p role="alert" className="error">
          {error}
        </p>
      )}
      <div className="columns">
        <section aria-label="仕様と確定要求">
          <h2>1. 確定要求と仕様</h2>
          <label>
            採点基準
            <select
              aria-label="採点基準"
              value={task || ""}
              onChange={(e) => {
                edit();
                setTask(e.target.value || null);
              }}
            >
              <option value="01-base-plate">合成課題01（独立gradeあり）</option>
              <option value="">自由仕様（人の独立要求確認が必要）</option>
            </select>
          </label>
          <label>
            確定要求
            <textarea
              aria-label="確定要求"
              rows={8}
              value={requirements}
              onChange={(e) => {
                edit();
                setRequirements(e.target.value);
              }}
            />
          </label>
          <label>
            未確定事項（1行1件）
            <textarea
              aria-label="未確定事項"
              rows={2}
              value={questions}
              onChange={(e) => {
                edit();
                setQuestions(e.target.value);
              }}
            />
          </label>
          <label>
            DrawingSpec v1 JSON
            <textarea
              aria-label="図面仕様JSON"
              className="code"
              rows={20}
              value={spec}
              onChange={(e) => {
                edit();
                setSpec(e.target.value);
              }}
            />
          </label>
          <button
            disabled={busy || !token || !dirty}
            onClick={() => perform("create")}
          >
            新しい版として保存
          </button>
          <button disabled={disabled} onClick={() => perform("validate")}>
            検証
          </button>
          <button disabled={disabled} onClick={() => perform("preview")}>
            プレビュー生成
          </button>
          <label className="inline">
            <input
              type="checkbox"
              checked={useOpenUI}
              onChange={(e) => setOpenUI(e.target.checked)}
            />
            任意のOpenUI固定fixtureを表示
          </label>
          {useOpenUI && !uiError ? (
            <Boundary>
              <Renderer
                library={library}
                response={fixture}
                isStreaming={false}
                onAction={() =>
                  setError(
                    "OpenUIからの実行・承認操作は許可されません。固定操作を使ってください。",
                  )
                }
                onError={(errors) => setUIError(errors.length > 0)}
              />
            </Boundary>
          ) : (
            <section>
              <h3>固定の確認項目</h3>
              <ul>
                <li>寸法・穴数・中心位置</li>
                <li>単位・尺度・画層</li>
                <li>未確定の公差・材質を補わない</li>
              </ul>
            </section>
          )}
          {uiError && (
            <p role="alert">
              OpenUIの表示に失敗しました。固定フォームを維持しています。
            </p>
          )}
        </section>
        <section aria-label="プレビューと確認">
          <h2>2. 同版プレビューと独立確認</h2>
          {!previewReady && (
            <p role="alert">
              古い画像・未保存の変更・読込未完了の画像は承認できません。
            </p>
          )}
          {visiblePreview ? (
            <img
              key={visiblePreview.url}
              className="preview"
              src={visiblePreview.url}
              onLoad={() => {
                if (visiblePreview.generation === epoch.current)
                  setLoadedPreview(visiblePreview.url);
              }}
              onError={() => {
                if (visiblePreview.generation !== epoch.current) return;
                setLoadedPreview("");
                setConfirmed(false);
                setPreviewError(
                  "プレビュー画像を表示できません。承認せず、新しい版でやり直すか、起動用URLから開き直してください。",
                );
              }}
              alt="検証したrevisionの図面プレビュー"
            />
          ) : (
            <p>プレビューは未生成です。</p>
          )}
          {previewError && <p role="alert">{previewError}</p>}
          <p>
            画像を確認できない場合は承認しないでください。SVGは画像として表示し、生HTMLには挿入しません。
          </p>
          <h3>診断（警告も要確認）</h3>
          <table>
            <thead>
              <tr>
                <th>区分</th>
                <th>code / path</th>
                <th>内容・修正案</th>
              </tr>
            </thead>
            <tbody>
              {(["errors", "warnings"] as const).flatMap((kind) =>
                (revision?.validation?.[kind] || []).map((d, i) => (
                  <tr key={kind + i}>
                    <td>{kind === "errors" ? "エラー" : "警告"}</td>
                    <td>
                      <code>{d.code}</code>
                      <br />
                      {d.path}
                    </td>
                    <td>
                      {d.message}
                      <br />
                      {d.hint}
                    </td>
                  </tr>
                )),
              )}
            </tbody>
          </table>
          <h3>差分</h3>
          <pre className="diff" tabIndex={0} aria-label="仕様差分">
            {revision?.diff || "初回または差分なし"}
          </pre>
          <fieldset disabled={disabled || !revision?.preview}>
            <legend>独立した要求・警告の確認（モデルに委任しない）</legend>
            {reviewKeys.map((key) => (
              <label className="inline" key={key}>
                <input
                  type="checkbox"
                  checked={!!checks[key]}
                  onChange={(e) =>
                    setChecks({ ...checks, [key]: e.target.checked })
                  }
                />
                {labels[key]}
              </label>
            ))}
            <button
              disabled={reviewKeys.some((k) => !checks[k])}
              onClick={() => perform("review")}
            >
              要求確認を記録
            </button>
          </fieldset>
          <label className="inline">
            <input
              type="checkbox"
              disabled={disabled || !reviewed || !previewReady}
              checked={confirmed}
              onChange={(e) => setConfirmed(e.target.checked)}
            />
            この版のプレビューを目視確認した
          </label>
          <button
            disabled={disabled || !reviewed || !confirmed || !previewReady}
            onClick={() => perform("approve")}
          >
            この版を明示承認
          </button>
          <button
            disabled={disabled || !revision?.confirmationToken}
            onClick={() => perform("build")}
          >
            承認版のLSPを生成
          </button>
          <button disabled={disabled || !revision?.build} onClick={download}>
            LSPをダウンロード
          </button>
          <p>
            AutoCADは起動しません。新規図面での実行・実機確認は別の判断です。
          </p>
        </section>
      </div>
    </main>
  );
}
createRoot(document.getElementById("root")!).render(<App />);
