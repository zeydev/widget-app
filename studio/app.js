// Sill studio browser app. Plain JavaScript, no build.
//
// Rendering happens here, from the same language modules the server uses.
// Generation streams from /api/generate as server-sent events.

import { renderWidget, widgetCss } from "/lang/render.ts";
import { buildContext } from "/lang/context.ts";
import { findingFor } from "/lang/policy.ts";
import { validate } from "/lang/validator.ts";

const SIZE_ORDER = ["small", "medium", "large", "extraLarge"];
const SIZE_WORD = { small: "Small", medium: "Medium", large: "Large", extraLarge: "Extra large" };
const SIZE_SHORT = { small: "S", medium: "M", large: "L", extraLarge: "XL" };
const CARD_SCALE = { small: 0.95, medium: 0.62, large: 0.62, extraLarge: 0.62 };
const CANVAS = { small: { w: 170, h: 170 }, medium: { w: 364, h: 170 }, large: { w: 364, h: 382 }, extraLarge: { w: 364, h: 594 } };
const REDUCED_MOTION = window.matchMedia("(prefers-reduced-motion: reduce)");

const style = document.createElement("style");
style.textContent = widgetCss();
document.head.append(style);

const threadEl = document.getElementById("thread");
const welcomeEl = document.getElementById("welcome");
const promptEl = document.getElementById("prompt");
const composerEl = document.getElementById("composer");
const sendEl = document.getElementById("send");
const stopEl = document.getElementById("stop");
const sizesEl = document.getElementById("sizes");
const modeEl = document.getElementById("mode");
const statusEl = document.getElementById("status");
const bridgeField = document.getElementById("bridgeField");
const bridgeToken = document.getElementById("bridgeToken");
const modelEl = document.getElementById("model");
const effortFieldEl = document.getElementById("effortField");
const effortEl = document.getElementById("effort");
const exampleEl = document.getElementById("example");
const newEl = document.getElementById("new");
const stageEl = document.getElementById("stage");
const stageWidgetEl = document.getElementById("stageWidget");
const stageEmptyEl = document.getElementById("stageEmpty");
const stageControlsEl = document.getElementById("stageControls");
const stageSizesEl = document.getElementById("stageSizes");
const stageDarkEl = document.getElementById("stageDark");
const stageTitleEl = document.getElementById("stageTitle");
const checkerTitleEl = document.getElementById("checkerTitle");
const checkerMetaEl = document.getElementById("checkerMeta");
const checkerBodyEl = document.getElementById("checkerBody");

const state = {
  model: "",
  effortDescriptors: {},
  sizes: ["small"],
  current: null,
  currentTitle: "",
  busy: false,
  controller: null,
  examples: [],
  stage: { design: null, size: "small", dark: false, title: "" },
};

// ---------- small helpers ----------

function designSizes(design) {
  if (design === null || typeof design !== "object") return [];
  const layouts = design.layouts;
  if (layouts === null || typeof layouts !== "object" || Array.isArray(layouts)) return [];
  return SIZE_ORDER.filter((size) => layouts[size] !== undefined);
}

function contextFor(design) {
  return buildContext(design, { now: new Date() });
}

function seconds(ms) {
  return `${(ms / 1000).toFixed(1)}s`;
}

function clock(ms) {
  const total = Math.max(0, Math.floor(ms / 1000));
  return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, "0")}`;
}

function plural(count, word) {
  return `${count} ${word}${count === 1 ? "" : "s"}`;
}

function truncate(text, max) {
  const clean = text.replace(/\s+/g, " ").trim();
  return clean.length <= max ? clean : clean.slice(0, max - 1).trimEnd() + "\u2026";
}

function element(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

function setStatus(text) {
  statusEl.textContent = text;
}

function scrollThread() {
  threadEl.scrollTop = threadEl.scrollHeight;
}

function effortDescriptorFor(selector) {
  const base = selector.split("#")[0];
  const descriptors = state.effortDescriptors[base];
  if (!Array.isArray(descriptors)) return undefined;
  return descriptors.find((d) => d?.type === "select" && Array.isArray(d.options));
}

function renderEffortOptions(selector) {
  const descriptor = effortDescriptorFor(selector);
  effortEl.textContent = "";
  if (descriptor === undefined) {
    effortFieldEl.hidden = true;
    return;
  }
  effortFieldEl.hidden = false;
  const hash = selector.indexOf("#");
  const picked = hash === -1 ? "" : selector.slice(hash + 1);
  for (const option of descriptor.options) {
    const el = document.createElement("option");
    el.value = option.id;
    el.textContent = option.id + (option.isDefault ? " (default)" : "");
    if (option.id === picked || (picked === "" && option.isDefault === true)) el.selected = true;
    effortEl.append(el);
  }
}

function composedModel() {
  const typed = modelEl.value.trim() || state.model;
  if (typed.includes("#")) return typed;
  if (effortFieldEl.hidden) return typed;
  const effort = effortEl.value;
  if (!effort) return typed;
  const descriptor = effortDescriptorFor(typed);
  const fallback = descriptor?.options.find((o) => o.isDefault)?.id;
  if (effort === fallback) return typed;
  return `${typed}#${effort}`;
}

modelEl.addEventListener("input", () => renderEffortOptions(modelEl.value.trim()));

function hideWelcome() {
  if (welcomeEl !== null && welcomeEl.parentElement !== null) welcomeEl.remove();
}

function checkedSizes(design) {
  const available = designSizes(design);
  return available.length > 0 ? available : SIZE_ORDER;
}

// ---------- size picker ----------

function renderPicker() {
  for (const chip of sizesEl.querySelectorAll("[data-size]")) {
    const key = chip.dataset.size;
    if (key === "all") {
      chip.setAttribute("aria-pressed", state.sizes.length === SIZE_ORDER.length ? "true" : "false");
      continue;
    }
    chip.setAttribute("aria-pressed", state.sizes.includes(key) ? "true" : "false");
  }
}

function setSizes(sizes) {
  const picked = SIZE_ORDER.filter((size) => sizes.includes(size));
  state.sizes = picked.length > 0 ? picked : ["small"];
  renderPicker();
}

sizesEl.addEventListener("click", (event) => {
  const chip = event.target.closest("[data-size]");
  if (chip === null) return;
  const key = chip.dataset.size;
  if (key === "all") {
    setSizes(SIZE_ORDER.filter((size) => size !== "extraLarge"));
    return;
  }
  const next = state.sizes.includes(key)
    ? state.sizes.filter((size) => size !== key)
    : [...state.sizes, key];
  setSizes(next.length === 0 ? [key] : next);
});

// ---------- stage ----------

function stageScale(size) {
  const canvas = CANVAS[size];
  const width = Math.max(120, stageEl.clientWidth - 88);
  const height = Math.max(120, stageEl.clientHeight - 88);
  return Math.max(0.4, Math.min(2, Math.min(width / canvas.w, height / canvas.h)));
}

function renderStageControls(sizes, effectiveSize) {
  stageSizesEl.textContent = "";
  if (sizes.length <= 1) return;
  for (const size of sizes) {
    const button = element("button", "", SIZE_SHORT[size]);
    button.type = "button";
    button.dataset.size = size;
    button.setAttribute("aria-label", SIZE_WORD[size]);
    button.setAttribute("aria-pressed", effectiveSize === size ? "true" : "false");
    button.addEventListener("click", () => {
      state.stage.size = size;
      renderStage();
    });
    stageSizesEl.append(button);
  }
}

function renderStage() {
  const design = state.stage.design;
  stageDarkEl.setAttribute("aria-pressed", state.stage.dark ? "true" : "false");
  if (design === null) {
    stageWidgetEl.textContent = "";
    stageEmptyEl.hidden = false;
    stageControlsEl.hidden = true;
    stageTitleEl.textContent = "No design yet";
    return;
  }
  const sizes = designSizes(design);
  const size = sizes.includes(state.stage.size) ? state.stage.size : sizes[0] ?? "small";
  const scale = stageScale(size);
  stageWidgetEl.innerHTML = renderWidget(design, size, {
    ctx: contextFor(design),
    dark: state.stage.dark,
    scale,
  });
  stageEmptyEl.hidden = true;
  stageControlsEl.hidden = false;
  stageTitleEl.textContent = state.stage.title || "Newest design";
  renderStageControls(sizes.length > 0 ? sizes : [size], size);
}

function showOnStage(design, title) {
  state.stage.design = design;
  if (title !== undefined) state.stage.title = title;
  renderStage();
}

stageDarkEl.addEventListener("click", () => {
  state.stage.dark = !state.stage.dark;
  renderStage();
});

let stageFrame = 0;
window.addEventListener("resize", () => {
  if (stageFrame !== 0) return;
  stageFrame = requestAnimationFrame(() => {
    stageFrame = 0;
    renderStage();
  });
});

// ---------- checker panel ----------

function issueNode(finding) {
  const severity = finding.severity === "error" ? "error" : "warning";
  const label = severity === "error" ? "Error" : finding.action === "repair" ? "Repair" : "Advisory";
  const node = element("div", `issue ${severity}`);
  node.append(element("span", "issue-severity", label));
  const head = element("div", "issue-head");
  head.append(element("span", "issue-code", finding.code));
  head.append(element("span", "issue-path", finding.path));
  node.append(head);
  node.append(element("p", "issue-message", finding.message));
  if (typeof finding.fix === "string" && finding.fix.length > 0) {
    node.append(element("p", "issue-fix", finding.fix));
  }
  return node;
}

function collectFindings(result, errors, warnings) {
  const findings = Array.isArray(result.findings) ? result.findings.slice() : [];
  const seen = new Set();
  const remember = (finding) => {
    const key = `${finding.code}|${finding.path}|${finding.message}`;
    if (seen.has(key)) return;
    seen.add(key);
    findings.push(finding);
  };
  for (const finding of findings) seen.add(`${finding.code}|${finding.path}|${finding.message}`);
  for (const issue of errors) remember(findingFor(issue, "error"));
  for (const issue of warnings) remember(findingFor(issue, "warning"));
  return findings;
}

function renderChecker(result, design, metaText) {
  checkerBodyEl.textContent = "";
  if (result === null || result === undefined) {
    checkerTitleEl.textContent = "Nothing to check";
    checkerMetaEl.textContent = "";
    checkerBodyEl.append(element("p", "checker-empty", "Errors and warnings for the newest design appear here, with node paths."));
    return;
  }

  const errors = Array.isArray(result.errors) ? result.errors : [];
  const warnings = Array.isArray(result.warnings) ? result.warnings : [];
  const findings = collectFindings(result, errors, warnings);
  const sizes = design === null || design === undefined ? [] : designSizes(design);

  if (errors.length === 0) {
    checkerTitleEl.textContent = warnings.length === 0 ? "No errors, no warnings" : `No errors, ${plural(warnings.length, "warning")}`;
  } else {
    checkerTitleEl.textContent = `${plural(errors.length, "error")}, ${plural(warnings.length, "warning")}`;
  }
  checkerMetaEl.textContent = metaText ?? (sizes.length > 0 ? sizes.join(" · ") : "");

  const actionable = findings.some((finding) => finding.action === "block" || finding.action === "repair");
  checkerBodyEl.append(
    element(
      "p",
      actionable ? "checker-summary-bad" : "checker-summary-ok",
      actionable ? "The design needs a repair." : "The design passes the checker.",
    ),
  );
  for (const finding of findings) checkerBodyEl.append(issueNode(finding));
  if (findings.length === 0) {
    checkerBodyEl.append(element("p", "checker-empty", "Nothing to fix."));
  }
}

// ---------- clipboard and download ----------

async function copyText(text) {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    const area = element("textarea");
    area.value = text;
    area.style.position = "fixed";
    area.style.opacity = "0";
    document.body.append(area);
    area.select();
    let ok = false;
    try {
      ok = document.execCommand("copy");
    } catch {
      ok = false;
    }
    area.remove();
    return ok;
  }
}

function slug(text) {
  return text.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 48) || "sill-widget";
}

function downloadJson(design, title) {
  const blob = new Blob([JSON.stringify(design, null, 2) + "\n"], { type: "application/json" });
  const url = URL.createObjectURL(blob);
  const link = element("a");
  link.href = url;
  link.download = `${slug(title)}.json`;
  document.body.append(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(url), 2000);
}

// ---------- result cards ----------

function createControls(card) {
  const controls = card.controlsEl;
  controls.textContent = "";
  controls.hidden = false;

  const sizes = designSizes(card.design);
  if (sizes.length > 0) {
    const segmented = element("div", "segmented");
    segmented.setAttribute("role", "group");
    segmented.setAttribute("aria-label", "Card size");
    for (const size of sizes) {
      const button = element("button", "", SIZE_SHORT[size]);
      button.type = "button";
      button.dataset.size = size;
      button.setAttribute("aria-label", SIZE_WORD[size]);
      button.setAttribute("aria-pressed", card.size === size ? "true" : "false");
      button.addEventListener("click", () => {
        card.size = size;
        for (const other of segmented.querySelectorAll("button")) {
          other.setAttribute("aria-pressed", other.dataset.size === size ? "true" : "false");
        }
        renderCard(card);
      });
      segmented.append(button);
    }
    controls.append(segmented);
  }

  const dark = element("button", "button button-quiet button-small", "Dark");
  dark.type = "button";
  dark.setAttribute("aria-pressed", card.dark ? "true" : "false");
  dark.addEventListener("click", () => {
    card.dark = !card.dark;
    dark.setAttribute("aria-pressed", card.dark ? "true" : "false");
    renderCard(card);
  });
  controls.append(dark);

  const actions = element("div", "card-actions");

  const json = element("button", "button button-quiet", "JSON");
  json.type = "button";
  json.addEventListener("click", () => {
    card.jsonEl.hidden = !card.jsonEl.hidden;
    json.setAttribute("aria-pressed", card.jsonEl.hidden ? "false" : "true");
    if (!card.jsonEl.hidden) {
      card.jsonEl.textContent = JSON.stringify(card.design, null, 2);
      card.jsonEl.scrollTop = 0;
    }
  });
  actions.append(json);

  const copy = element("button", "button button-quiet", "Copy");
  copy.type = "button";
  copy.addEventListener("click", async () => {
    const ok = await copyText(JSON.stringify(card.design, null, 2));
    copy.textContent = ok ? "Copied" : "No clipboard";
    setTimeout(() => {
      copy.textContent = "Copy";
    }, 1400);
  });
  actions.append(copy);

  const download = element("button", "button button-quiet", "Download");
  download.type = "button";
  download.addEventListener("click", () => downloadJson(card.design, card.title));
  actions.append(download);

  controls.append(actions);
}

function renderCard(card) {
  if (card.design === null) return;
  const sizes = designSizes(card.design);
  if (!sizes.includes(card.size)) card.size = sizes[0] ?? "small";
  card.previewEl.innerHTML = renderWidget(card.design, card.size, {
    ctx: contextFor(card.design),
    dark: card.dark,
    scale: CARD_SCALE[card.size],
  });
  if (card.controlsEl.hidden) {
    createControls(card);
  } else {
    const sizesNow = sizes.join(",");
    if (card.controlsSizes !== sizesNow) createControls(card);
  }
  card.controlsSizes = sizes.join(",");
}

function setCardMeta(card, text) {
  card.metaEl.textContent = text;
}

function startCardClock(card) {
  stopCardClock(card);
  card.timer = setInterval(() => {
    if (card.phase === "thinking") setCardMeta(card, `Thinking ${clock(performance.now() - card.startedAt)}`);
    else if (card.phase === "writing") setCardMeta(card, `Writing ${clock(performance.now() - card.startedAt)}`);
  }, 200);
}

function stopCardClock(card) {
  if (card.timer !== undefined) {
    clearInterval(card.timer);
    card.timer = undefined;
  }
}

function createCard({ kind, title, caption }) {
  const el = element("article", "card");
  el.dataset.kind = kind;
  el.dataset.state = "thinking";

  const head = element("header", "card-head");
  const label = element("span", "card-label");
  label.append(element("span", "live-dot"));
  const labelText = element("span", "", kind === "example" ? "Example" : "Result");
  label.append(labelText);
  const meta = element("span", "card-meta", "Thinking");
  head.append(label, meta);

  const captionEl = element("p", "card-caption");
  if (caption) {
    captionEl.textContent = caption;
    captionEl.style.paddingTop = "10px";
  } else {
    captionEl.hidden = true;
  }

  const preview = element("div", "card-preview");
  const note = element("p", "card-note");
  note.hidden = true;
  const errorEl = element("div", "card-error");
  errorEl.hidden = true;
  const controls = element("div", "card-controls");
  controls.hidden = true;
  const checkEl = element("div", "card-check");
  checkEl.hidden = true;
  const jsonEl = element("pre", "card-json");
  jsonEl.hidden = true;

  el.append(head, captionEl, preview, note, errorEl, controls, checkEl, jsonEl);

  const card = {
    el,
    title,
    design: null,
    size: "small",
    dark: false,
    phase: "thinking",
    attempts: 1,
    startedAt: performance.now(),
    endedAt: null,
    check: null,
    previewEl: preview,
    metaEl: meta,
    noteEl: note,
    errorEl,
    controlsEl: controls,
    checkEl,
    jsonEl,
    labelEl: labelText,
    controlsSizes: "",
    timer: undefined,
  };

  card.begin = () => {
    card.startedAt = performance.now();
    card.phase = "thinking";
    card.el.dataset.state = "thinking";
    startCardClock(card);
  };

  card.showDesign = (design, live) => {
    card.design = design;
    card.phase = live ? "writing" : card.phase;
    if (live && card.el.dataset.state === "thinking") {
      card.el.dataset.state = "writing";
      card.labelEl.textContent = "Result";
    }
    renderCard(card);
  };

  card.repair = (errors) => {
    card.attempts += 1;
    card.noteEl.hidden = false;
    card.noteEl.textContent = `Repair turn ${card.attempts - 1}: ${plural(errors.length, "checker error")} sent back to the model.`;
  };

  card.checked = (result) => {
    card.check = result;
    card.checkEl.hidden = false;
    card.checkEl.textContent = result.ok
      ? "Checker: no errors."
      : `Checker: ${plural(result.errors.length, "error")}, ${plural(result.warnings.length, "warning")}.`;
  };

  card.finish = (event, elapsedMs) => {
    stopCardClock(card);
    card.endedAt = performance.now();
    card.phase = "done";
    card.el.dataset.state = "done";
    card.labelEl.textContent = "Result";
    if (card.design === null) card.design = event.design;
    renderCard(card);
    const sizes = designSizes(card.design).join(", ");
    setCardMeta(card, `${sizes} \u00b7 ${seconds(elapsedMs)} \u00b7 ${plural(event.attempts, "attempt")}`);
    if (card.check !== null) card.checked(card.check);
  };

  card.fail = (message) => {
    stopCardClock(card);
    card.endedAt = performance.now();
    card.phase = "error";
    card.el.dataset.state = "error";
    card.labelEl.textContent = "Failed";
    setCardMeta(card, card.startedAt === null ? "Failed" : `Failed after ${seconds(performance.now() - card.startedAt)}`);
    card.errorEl.hidden = false;
    card.errorEl.textContent = message;
    if (card.design !== null) renderCard(card);
  };

  card.cancel = () => {
    stopCardClock(card);
    card.endedAt = performance.now();
    card.phase = "cancelled";
    card.el.dataset.state = "error";
    card.labelEl.textContent = "Stopped";
    setCardMeta(card, `Stopped after ${seconds(performance.now() - card.startedAt)}`);
    card.errorEl.hidden = false;
    card.errorEl.textContent = "Generation was stopped.";
    if (card.design !== null) renderCard(card);
  };

  return card;
}

function addTurn({ prompt, mode, sizes }) {
  hideWelcome();
  const turn = element("div", "turn");
  if (prompt !== undefined && prompt !== null) {
    const bubble = element("div", "bubble");
    bubble.append(element("span", "bubble-tag", `${mode === "edit" ? "Edit" : "Create"} \u00b7 ${sizes.join(", ")}`));
    bubble.append(document.createTextNode(prompt));
    turn.append(bubble);
  }
  const card = createCard({ kind: "result", title: prompt ?? "widget", caption: null });
  turn.append(card.el);
  threadEl.append(turn);
  scrollThread();
  return { turn, card };
}

function addExampleTurn(item) {
  hideWelcome();
  const turn = element("div", "turn");
  const card = createCard({
    kind: "example",
    title: item.title ?? "example",
    caption: item.prompt ? `"${item.prompt}"` : "",
  });
  card.design = item.design;
  card.phase = "done";
  card.el.dataset.state = "done";
  card.labelEl.textContent = `Example \u00b7 ${item.title ?? "untitled"}`;
  turn.append(card.el);
  threadEl.append(turn);
  renderCard(card);
  const result = validate(item.design, { now: new Date() });
  card.check = result;
  card.checkEl.hidden = false;
  card.checkEl.textContent = result.ok
    ? `Checker: no errors, ${plural(result.warnings.length, "warning")}.`
    : `Checker: ${plural(result.errors.length, "error")}, ${plural(result.warnings.length, "warning")}.`;
  setCardMeta(card, `example \u00b7 ${designSizes(item.design).join(", ")}`);
  scrollThread();
  return card;
}

// ---------- generation ----------

function updateBusyUi() {
  sendEl.disabled = state.busy;
  promptEl.disabled = state.busy;
  stopEl.hidden = !state.busy;
  exampleEl.disabled = state.busy;
  newEl.disabled = state.busy;
  for (const chip of sizesEl.querySelectorAll("button")) chip.disabled = state.busy;
  modeEl.textContent = state.current === null ? "Create" : "Edit";
  sendEl.textContent = state.busy ? "Generating" : "Send";
}

async function readEventStream(response, onEvent) {
  if (response.body === null) throw new Error("The server sent no stream.");
  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let buffer = "";
  while (true) {
    const { value, done } = await reader.read();
    if (done) break;
    buffer += decoder.decode(value, { stream: true });
    let split = buffer.indexOf("\n\n");
    while (split >= 0) {
      const block = buffer.slice(0, split);
      buffer = buffer.slice(split + 2);
      for (const line of block.split("\n")) {
        if (!line.startsWith("data:")) continue;
        const data = line.slice(5).trim();
        if (data.length === 0) continue;
        let event;
        try {
          event = JSON.parse(data);
        } catch {
          continue;
        }
        onEvent(event);
      }
      split = buffer.indexOf("\n\n");
    }
  }
}

async function sendPrompt() {
  const prompt = promptEl.value.trim();
  if (prompt.length === 0 || state.busy) return;
  const token = bridgeField.hidden ? "" : bridgeToken.value.trim();
  if (!bridgeField.hidden && !token) {
    setStatus("Enter the bridge token from your PC.");
    bridgeToken.focus();
    return;
  }

  const mode = state.current === null ? "create" : "edit";
  const sizes = [...state.sizes];
  const current = state.current;
  const model = composedModel();
  const startedAt = performance.now();

  const { card } = addTurn({ prompt, mode, sizes });
  card.begin();
  promptEl.value = "";
  state.busy = true;
  state.controller = new AbortController();
  updateBusyUi();
  setStatus(mode === "edit" ? "Editing the newest design." : "Creating a widget.");
  scrollThread();

  try {
    const response = await fetch("/api/generate", {
      method: "POST",
      headers: { "content-type": "application/json", ...(token ? { authorization: "Bearer " + token } : {}) },
      body: JSON.stringify({ mode, prompt, sizes, current, model, supports: ["fineCharts"] }),
      signal: state.controller.signal,
    });

    if (!response.ok) {
      let message = `The server returned ${response.status}.`;
      try {
        const body = await response.json();
        if (typeof body.error === "string") message = body.error;
      } catch {
        // Keep the status message.
      }
      if (response.status === 401) {
        bridgeField.hidden = false;
        bridgeToken.value = "";
        promptEl.value = prompt;
        message = "Check the bridge token and send again.";
        bridgeToken.focus();
      }
      card.fail(message);
      setStatus(message);
      return;
    }

    let finished = false;
    await readEventStream(response, (event) => {
      if (event.type === "delta") {
        if (card.phase === "thinking") {
          card.phase = "writing";
          card.el.dataset.state = "writing";
        }
      } else if (event.type === "partial") {
        card.showDesign(event.design, true);
        if (!finished) showOnStage(event.design, "Writing");
      } else if (event.type === "checked") {
        card.checked(event.result);
        renderChecker(event.result, card.design ?? current);
      } else if (event.type === "repair") {
        card.repair(event.errors);
      } else if (event.type === "done") {
        finished = true;
        card.showDesign(event.design, false);
        card.finish(event, performance.now() - startedAt);
        state.current = event.design;
        state.currentTitle = truncate(prompt, 70);
        setSizes(designSizes(event.design));
        const finalSizes = designSizes(event.design);
        if (!finalSizes.includes(state.stage.size)) state.stage.size = finalSizes[0] ?? state.stage.size;
        showOnStage(event.design, state.currentTitle);
        const result = card.check ?? validate(event.design, { now: new Date() });
        card.checked(result);
        renderChecker(result, event.design);
        setStatus(`Done in ${seconds(performance.now() - startedAt)}. ${plural(event.attempts, "attempt")}.`);
      } else if (event.type === "error") {
        card.fail(event.message);
        setStatus(event.message);
      }
    });

    if (!finished && card.phase !== "error" && card.phase !== "cancelled") {
      card.fail("The stream ended before the model returned a design.");
      setStatus("The stream ended early.");
    }
  } catch (error) {
    if (error.name === "AbortError") {
      card.cancel();
      setStatus("Stopped.");
    } else {
      const message = error instanceof Error ? error.message : String(error);
      card.fail(message);
      setStatus(message);
    }
  } finally {
    state.busy = false;
    state.controller = null;
    stopCardClock(card);
    updateBusyUi();
    scrollThread();
  }
}

composerEl.addEventListener("submit", (event) => {
  event.preventDefault();
  void sendPrompt();
});

promptEl.addEventListener("keydown", (event) => {
  if (event.key === "Enter" && !event.shiftKey) {
    event.preventDefault();
    void sendPrompt();
  }
});

stopEl.addEventListener("click", () => {
  state.controller?.abort();
});

// ---------- examples and app boot ----------

async function fetchJson(path) {
  const response = await fetch(path);
  if (!response.ok) {
    let message = `${path} returned ${response.status}.`;
    try {
      const body = await response.json();
      if (typeof body.error === "string") message = body.error;
    } catch {
      // Keep the status message.
    }
    throw new Error(message);
  }
  return response.json();
}

async function loadExamples() {
  const list = await fetchJson("/api/examples");
  state.examples = Array.isArray(list) ? list : [];
  for (const item of state.examples) {
    const option = element("option", "", item.title ?? item.file ?? "Example");
    option.value = item.file ?? "";
    exampleEl.append(option);
  }
}

function resetThread() {
  state.current = null;
  state.currentTitle = "";
  state.stage = { design: null, size: "small", dark: false, title: "" };
  threadEl.textContent = "";
  threadEl.append(welcomeEl);
  state.sizes = ["small"];
  renderPicker();
  renderStage();
  renderChecker(null, null);
  updateBusyUi();
  setStatus("New widget. Describe what you want.");
  promptEl.focus();
}

exampleEl.addEventListener("change", () => {
  const file = exampleEl.value;
  exampleEl.value = "";
  if (!file) return;
  const item = state.examples.find((entry) => entry.file === file);
  if (item === undefined) return;
  if (state.busy) return;
  addExampleTurn(item);
  state.current = item.design;
  state.currentTitle = item.title ?? "Example";
  state.stage.dark = false;
  showOnStage(item.design, `Example \u00b7 ${item.title ?? "untitled"}`);
  setSizes(designSizes(item.design));
  renderChecker(validate(item.design, { now: new Date() }), item.design);
  updateBusyUi();
  setStatus("Example loaded. Your next message edits it.");
  promptEl.focus();
});

newEl.addEventListener("click", () => {
  if (state.busy) return;
  resetThread();
});

async function boot() {
  try {
    const config = await fetchJson("/api/config");
    bridgeField.hidden = !config.requiresBridgeToken;
    state.model = typeof config.model === "string" ? config.model : "";
    modelEl.value = state.model;
    state.effortDescriptors = {};
    for (const group of Array.isArray(config.groups) ? config.groups : []) {
      const descriptors = group?.optionDescriptors;
      if (descriptors !== null && typeof descriptors === "object") {
        Object.assign(state.effortDescriptors, descriptors);
      }
    }
    renderEffortOptions(state.model);
  } catch (error) {
    setStatus(error instanceof Error ? error.message : String(error));
  }
  try {
    await loadExamples();
  } catch (error) {
    setStatus(error instanceof Error ? error.message : String(error));
  }
  renderPicker();
  renderStage();
  renderChecker(null, null);
  updateBusyUi();
  if (REDUCED_MOTION.matches) threadEl.style.scrollBehavior = "auto";
}

void boot();
