// Keycord site. No tracking, no requests: everything here runs on the page.
(() => {
  const $ = (s, el = document) => el.querySelector(s);
  const $$ = (s, el = document) => [...el.querySelectorAll(s)];
  const T = JSON.parse($("[data-i18n]").textContent);
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const lang = document.documentElement.lang;
  const fmt = new Intl.NumberFormat(lang);

  // ---- Entrances: the parts of each section rise in turn, once.
  const io = new IntersectionObserver((entries) => {
    for (const e of entries) if (e.isIntersecting) { e.target.classList.add("is-in"); io.unobserve(e.target); }
  }, { rootMargin: "0px 0px -12% 0px" });
  for (const el of $$("[data-reveal]")) {
    [...el.children].forEach((c, i) => c.style.setProperty("--i", i));
    io.observe(el);
  }

  // ---- Hero: the app's screens crossfade, like light changing in a room.
  const frames = $$(".hero__frame"), dots = $$(".hero__dots b"), cap = $("[data-hero-caption]");
  let cur = 0, timer = null;
  const show = (n) => {
    frames[cur].classList.remove("is-on"); dots[cur].classList.remove("is-on");
    cur = n; frames[cur].classList.add("is-on"); dots[cur].classList.add("is-on");
    cap.textContent = T.captions[cur];
  };
  const start = () => { if (!reduce && !timer) timer = setInterval(() => show((cur + 1) % frames.length), 5600); };
  const stop = () => { clearInterval(timer); timer = null; };
  document.addEventListener("visibilitychange", () => (document.hidden ? stop() : start()));
  start();

  // ---- The live keyboard: counts per key, nothing else.
  const ROWS = [
    [["Backquote", "`"], ["Digit1", "1"], ["Digit2", "2"], ["Digit3", "3"], ["Digit4", "4"], ["Digit5", "5"], ["Digit6", "6"], ["Digit7", "7"], ["Digit8", "8"], ["Digit9", "9"], ["Digit0", "0"], ["Minus", "-"], ["Equal", "="], ["Backspace", "⌫", 2]],
    [["Tab", "⇥", 1.5], ["KeyQ", "Q"], ["KeyW", "W"], ["KeyE", "E"], ["KeyR", "R"], ["KeyT", "T"], ["KeyY", "Y"], ["KeyU", "U"], ["KeyI", "I"], ["KeyO", "O"], ["KeyP", "P"], ["BracketLeft", "["], ["BracketRight", "]"], ["Backslash", "\\", 1.5]],
    [["CapsLock", "⇪", 1.75], ["KeyA", "A"], ["KeyS", "S"], ["KeyD", "D"], ["KeyF", "F"], ["KeyG", "G"], ["KeyH", "H"], ["KeyJ", "J"], ["KeyK", "K"], ["KeyL", "L"], ["Semicolon", ";"], ["Quote", "'"], ["Enter", "↩", 2.25]],
    [["ShiftLeft", "⇧", 2.25], ["KeyZ", "Z"], ["KeyX", "X"], ["KeyC", "C"], ["KeyV", "V"], ["KeyB", "B"], ["KeyN", "N"], ["KeyM", "M"], ["Comma", ","], ["Period", "."], ["Slash", "/"], ["ShiftRight", "⇧", 2.75]],
    [["ControlLeft", "⌃", 1.25], ["AltLeft", "⌥", 1.25], ["MetaLeft", "⌘", 1.5], ["Space", "", 6.25], ["MetaRight", "⌘", 1.5], ["AltRight", "⌥", 1.25], ["ArrowLeft", "←"], ["ArrowDown", "↓"], ["ArrowRight", "→"]],
  ];
  const kb = $("[data-kb]"), keys = new Map(), counts = new Map();
  for (const row of ROWS) {
    const r = document.createElement("div"); r.className = "kb__row";
    for (const [code, label, w] of row) {
      const b = document.createElement("button");
      b.type = "button"; b.className = "kb__k"; b.dataset.code = code;
      if (w) b.style.setProperty("--w", w);
      b.setAttribute("aria-label", label || "Space");
      b.innerHTML = `<span>${label.replace("<", "&lt;")}</span>`;
      b.tabIndex = -1;
      r.append(b); keys.set(code, b);
    }
    kb.append(r);
  }
  // One tab stop for the whole keyboard; arrow keys are typed, not used to move.
  keys.get("KeyA").tabIndex = 0;
  const json = $("[data-json]"), countEl = $("[data-count]");
  const nameOf = (code) => code.replace(/^Key|^Digit/, "");
  const paint = () => {
    const max = Math.max(1, ...counts.values());
    let total = 0;
    for (const [code, b] of keys) {
      const n = counts.get(code) || 0; total += n;
      b.style.setProperty("--h", n ? (0.25 + 0.75 * n / max).toFixed(3) : 0);
      if (n) b.dataset.hot = ""; else delete b.dataset.hot;
    }
    const sorted = [...counts].sort((a, b) => b[1] - a[1]);
    json.textContent = sorted.length
      ? "{\n" + sorted.map(([c, n]) => `  "${nameOf(c)}": ${n}`).join(",\n") + "\n}"
      : "{}";
    countEl.textContent = !total ? T.countZero
      : total === 1 ? T.countOne
      : T.count.replace("{n}", fmt.format(total)).replace("{k}", fmt.format(counts.size));
  };
  const press = (code) => {
    const b = keys.get(code); if (!b) return false;
    counts.set(code, (counts.get(code) || 0) + 1);
    b.classList.add("is-down"); setTimeout(() => b.classList.remove("is-down"), 110);
    paint(); return true;
  };
  kb.addEventListener("click", (e) => { const b = e.target.closest(".kb__k"); if (b && e.detail !== 0) press(b.dataset.code); });
  $("[data-clear]").addEventListener("click", () => { counts.clear(); paint(); });

  // Count real typing while the demo is on screen, unless the visitor is in a field.
  let liveVisible = false;
  new IntersectionObserver(([e]) => { liveVisible = e.isIntersecting; }, { threshold: 0.35 }).observe($("#try"));
  addEventListener("keydown", (e) => {
    if (!liveVisible || e.repeat) return;
    const t = e.target, inField = t.closest && t.closest("input, textarea, select, [contenteditable]");
    if (inField) return;
    const onKb = kb.contains(t);
    if (!onKb && (e.code === "Tab" || e.code === "Enter" || e.code === "Space") && t !== document.body) return;
    if (e.metaKey && !/^Meta/.test(e.code)) return; // leave ⌘ shortcuts to the browser
    if (press(e.code) && (onKb || e.code === "Space") && e.code !== "Tab") e.preventDefault();
  });
  paint();

  // ---- Does it know my keyboard?
  const brands = JSON.parse($("[data-brand-data]").textContent);
  const tbody = $("[data-brands]"), empty = $("[data-empty]"), input = $("[data-search]");
  const FIRST = ["Wooting", "Keychron", "Logitech", "Apple", "Razer", "Corsair", "HHKB (PFU)", "ZSA", "NuPhy", "Akko", "MonsGeek", "Ducky"];
  const esc = (s) => s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);
  const row = (b) => {
    const how = b.vendor && b.product ? T.howBoth : b.vendor ? T.howVendor : T.howProduct;
    const src = b.sources.length ? b.sources.join(", ") : "–";
    return `<tr><td>${esc(b.name)}</td><td>${how}</td><td>${esc(src)}</td></tr>`;
  };
  const list = (q) => {
    q = q.trim().toLowerCase();
    let shown;
    if (!q) shown = FIRST.map((n) => brands.find((b) => b.name === n)).filter(Boolean);
    else shown = brands.filter((b) => [b.name, ...(b.aliases || []), ...(b.models || [])].some((x) => x.toLowerCase().includes(q))).slice(0, 14);
    tbody.innerHTML = shown.map(row).join("")
      + (!q ? `<tr><td colspan="3" class="muted">${T.more.replace("{n}", brands.length - shown.length)}</td></tr>` : "");
    empty.hidden = shown.length > 0;
  };
  input.addEventListener("input", () => list(input.value));
  list("");

  // ---- Settings sentences: a switch opens what it does.
  for (const sw of $$(".switch")) {
    sw.addEventListener("click", () => {
      const on = sw.getAttribute("aria-checked") !== "true";
      sw.setAttribute("aria-checked", on);
      sw.closest(".band").classList.toggle("is-on", on);
    });
  }

  // ---- How to start: one slider drives both halves.
  const steps = JSON.parse($("[data-steps]").textContent);
  const range = $("[data-steps-range]"), pics = $$("[data-step-pic]"), names = $$("[data-step-names] button");
  const clause = $("[data-step-clause]"), detail = $("[data-step-detail]");
  let step = 0;
  const goStep = (n) => {
    if (n === step) return;
    step = n; range.value = n;
    range.style.setProperty("--p", `${(n / 3) * 100}%`);
    pics.forEach((p, i) => p.classList.toggle("is-on", i === n));
    names.forEach((b, i) => (i === n ? b.setAttribute("aria-current", "step") : b.removeAttribute("aria-current")));
    const swap = () => { clause.innerHTML = steps[n].clause; detail.innerHTML = steps[n].detail; clause.classList.remove("is-out"); detail.classList.remove("is-out"); };
    if (reduce) swap();
    else { clause.classList.add("is-out"); detail.classList.add("is-out"); setTimeout(swap, 200); }
  };
  range.addEventListener("input", () => goStep(+range.value));
  names.forEach((b, i) => b.addEventListener("click", () => goStep(i)));

  // ---- FAQ cards: one open at a time.
  const qs = $$(".card__q");
  for (const q of qs) {
    q.addEventListener("click", () => {
      const open = q.getAttribute("aria-expanded") !== "true";
      for (const other of qs) { other.setAttribute("aria-expanded", "false"); $("#" + other.getAttribute("aria-controls")).hidden = true; }
      if (open) { q.setAttribute("aria-expanded", "true"); $("#" + q.getAttribute("aria-controls")).hidden = false; }
    });
  }

  // ---- Install: download or Homebrew.
  const tabs = $$("[data-tab]");
  const pick = (name, focus) => {
    for (const t of tabs) {
      const on = t.dataset.tab === name;
      t.setAttribute("aria-selected", on); t.tabIndex = on ? 0 : -1;
      $("#" + t.getAttribute("aria-controls")).hidden = !on;
      if (on && focus) t.focus();
    }
  };
  tabs.forEach((t, i) => {
    t.addEventListener("click", () => pick(t.dataset.tab));
    t.addEventListener("keydown", (e) => {
      if (e.key === "ArrowRight" || e.key === "ArrowLeft") { e.preventDefault(); pick(tabs[(i + 1) % 2].dataset.tab, true); }
    });
  });
  for (const a of $$("[data-pane]")) a.addEventListener("click", () => pick(a.dataset.pane));
  const copy = $("[data-copy]");
  copy.addEventListener("click", async () => {
    const label = copy.firstElementChild, was = label.textContent;
    try { await navigator.clipboard.writeText($("[data-brew]").textContent); label.textContent = copy.dataset.copied; }
    catch { getSelection().selectAllChildren($("[data-brew]")); }
    setTimeout(() => (label.textContent = was), 1800);
  });
})();
