// Keycord site. No tracking, no requests: everything here runs on the page and forgets
// itself when you leave. The keyboard counts with Keycord's own rules, ported from
// Sources/KeycordCore (Ergonomics.swift, StatsRecorder.swift); site/check.py keeps them in step.
(() => {
  const $ = (s, el = document) => el.querySelector(s);
  const $$ = (s, el = document) => [...el.querySelectorAll(s)];
  const T = JSON.parse($("[data-i18n]").textContent);
  const root = document.documentElement;
  const lang = root.lang;
  const fmt = new Intl.NumberFormat(lang);
  const fmt1 = new Intl.NumberFormat(lang, { maximumFractionDigits: 1, minimumFractionDigits: 1 });
  const fmt2 = new Intl.NumberFormat(lang, { maximumFractionDigits: 2, minimumFractionDigits: 2 });
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const touch = matchMedia("(hover: none) and (pointer: coarse)").matches;
  const fill = (s, o) => s.replace(/\{(\w)\}/g, (_, k) => o[k]);
  root.classList.add("motion");
  if (touch) root.classList.add("is-touch");

  // ---------- Rolling digits ----------
  const rollCache = new WeakMap();
  const roll = (el, text) => {
    if (!el || rollCache.get(el) === text) return;
    rollCache.set(el, text);
    if (reduce) { el.textContent = text; return; }
    // A hidden copy for screen readers; the drums beside it are only for the eye.
    let sr = el.firstElementChild, drums = el.lastElementChild;
    if (!sr || !sr.classList.contains("sr")) {
      el.textContent = "";
      sr = document.createElement("span"); sr.className = "sr";
      drums = document.createElement("span"); drums.className = "roll__drums"; drums.setAttribute("aria-hidden", "true");
      el.append(sr, drums);
    }
    sr.textContent = text;
    const chars = [...text];
    if (drums.childElementCount !== chars.length || [...drums.children].some((c, i) => (c.className === "d") !== /\d/.test(chars[i]))) {
      drums.textContent = "";
      for (const ch of chars) {
        const s = document.createElement("span");
        if (/\d/.test(ch)) { s.className = "d"; s.innerHTML = "<span>" + [..."0123456789"].map((d) => `<i>${d}</i>`).join("") + "</span>"; }
        else { s.className = "c"; s.textContent = ch; }
        drums.append(s);
      }
    }
    [...drums.children].forEach((c, i) => { if (c.className === "d") c.firstChild.style.setProperty("--n", chars[i]); });
  };
  const rolls = (name, text) => $$(`[data-roll="${name}"]`).forEach((el) => roll(el, text));

  // ---------- Entrances ----------
  // Headings rise word by word; blocks arrive in reading order. Nothing is hidden until
  // this script has run, so a page without it is simply still.
  for (const h of $$("[data-lines]")) {
    let wi = 0;
    for (const node of [...h.childNodes]) {
      if (node.nodeType !== 3) continue;
      const frag = document.createDocumentFragment();
      // Chinese breaks only where the copy allows it: at <wbr> and after punctuation.
      const parts = lang.startsWith("zh") ? node.textContent.split(/(?<=[，、：；。？！])/) : node.textContent.split(/(\s+)/);
      for (const p of parts) {
        if (!p) continue;
        if (/^\s+$/.test(p)) { frag.append(p); continue; }
        const w = document.createElement("span"); w.className = "w";
        const inner = document.createElement("span"); inner.textContent = p; inner.style.setProperty("--wi", wi++);
        w.append(inner); frag.append(w);
      }
      node.replaceWith(frag);
    }
  }
  const groups = [".hero__side > *", ".ch__app", ".app__window", ".app__tabs", ".sort", ".privacy__lists > div", ".privacy__foot > *",
    ".ck", ".toy", ".hw__item", ".brands > .search", ".step", ".install__pair", ".q", ".foot__cols > *", ".care__head p", ".hw__head p", ".app__words .lead", ".privacy__intro .lead", ".install__words .lead"];
  for (const sel of groups) {
    const els = $$(sel);
    els.forEach((el) => { el.dataset.in = ""; el.style.setProperty("--i", [...el.parentElement.children].indexOf(el) % 6); });
  }
  const fold = innerHeight * 0.92;
  const io = new IntersectionObserver((entries) => {
    for (const e of entries) if (e.isIntersecting) {
      e.target.classList.add("is-in"); e.target.classList.remove("is-pre"); io.unobserve(e.target);
    }
  }, { rootMargin: "0px 0px -8% 0px" });
  const stage = $("[data-stage]"), story = $(".story");
  const intro = [$("#hero-title"), ...$$(".hero__side > *"), stage];
  for (const el of $$("[data-lines], [data-in]")) {
    if (intro.includes(el)) continue;
    if (el.getBoundingClientRect().top > fold) { el.classList.add("is-pre"); io.observe(el); }
  }
  // The first screen plays once, quickly: headline, words, then the keyboard.
  for (const el of intro) el.classList.add("is-pre");
  requestAnimationFrame(() => requestAnimationFrame(() => intro.forEach((el) => { el.classList.add("is-in"); el.classList.remove("is-pre"); })));

  // ---------- The keyboard: Keycord's ANSI 75% layout ----------
  // [event code, label, width in units, finger]; fingers 0–3 left pinky→index, 4/5 thumbs, 6–9 right index→pinky.
  const F = { lp: 0, lr: 1, lm: 2, li: 3, lt: 4, rt: 5, ri: 6, rm: 7, rr: 8, rp: 9 };
  const fingerOf = {};
  const put = (f, chars) => { for (const c of chars) fingerOf[c] = F[f]; };
  put("lp", "`1qaz"); put("lr", "2wsx"); put("lm", "3edc"); put("li", "45rtfgvb");
  put("ri", "67yuhjnm"); put("rm", "8ik,"); put("rr", "9ol."); put("rp", "0-=p[]\\;'/");
  const CH = { Backquote: "`", Minus: "-", Equal: "=", BracketLeft: "[", BracketRight: "]", Backslash: "\\", Semicolon: ";", Quote: "'", Comma: ",", Period: ".", Slash: "/" };
  const k = (code, label, w = 1, f) => {
    const ch = code.startsWith("Key") ? code.slice(3).toLowerCase() : code.startsWith("Digit") ? code.slice(5) : CH[code];
    return { code, label: label ?? (ch || "").toUpperCase(), w, f: f ?? (ch != null ? fingerOf[ch] : undefined), ch };
  };
  const fRow = ["lr", "lm", "li", "li", "li", "ri", "ri", "rm", "rr", "rp", "rp", "rp"];
  const L = (s) => [...s].map((c) => k(/[0-9]/.test(c) ? "Digit" + c : /[a-z]/.test(c) ? "Key" + c.toUpperCase() : Object.keys(CH).find((n) => CH[n] === c)));
  const ROWS = [
    [k("Escape", "esc", 1, F.lp), ...fRow.map((f, i) => k("F" + (i + 1), "F" + (i + 1), 1, F[f]))],
    [...L("`1234567890-="), k("Backspace", "⌫", 2, F.rp)],
    [k("Tab", "⇥", 1.5, F.lp), ...L("qwertyuiop[]"), k("Backslash", "\\", 1.5, F.rp)],
    [k("CapsLock", "⇪", 1.75, F.lp), ...L("asdfghjkl;'"), k("Enter", "⏎", 2.25, F.rp)],
    [k("ShiftLeft", "⇧", 2.25, F.lp), ...L("zxcvbnm,./"), k("ShiftRight", "⇧", 1.75, F.rp), k("ArrowUp", "↑", 1, F.rm)],
    [k("ControlLeft", "⌃", 1.25, F.lp), k("AltLeft", "⌥", 1.25, F.lp), k("MetaLeft", "⌘", 1.25, F.lt), k("Space", "", 6),
      k("MetaRight", "⌘", 1.25, F.rt), k("AltRight", "⌥", 1, F.rp), k("ArrowLeft", "←", 1, F.ri), k("ArrowDown", "↓", 1, F.rm), k("ArrowRight", "→", 1, F.rr)],
  ];
  const UNIT_MM = 19.05, ROW_HOME = 3;
  const kbEl = $("[data-kb]"), KEYS = new Map();
  ROWS.forEach((row, y) => {
    const r = document.createElement("div"); r.className = "kb__row";
    let x = 0;
    for (const key of row) {
      key.x = x + key.w / 2; key.y = y + 0.5; key.row = y; x += key.w;
      const b = document.createElement("button");
      b.type = "button"; b.className = "k"; b.tabIndex = -1;
      b.style.setProperty("--w", key.w); b.style.setProperty("--x", Math.round(key.x)); b.style.setProperty("--y", 5 - y);
      if (key.f != null) b.dataset.f = key.f;
      if (/^(Meta|Alt|Control|Shift)/.test(key.code)) b.dataset.mod = "";
      if (key.label.length > 1 || key.code === "Escape") b.dataset.small = "";
      b.setAttribute("aria-label", T.keyNames[key.code] || key.label);
      b.innerHTML = `<span>${key.label.replace(/&/g, "&amp;").replace(/</g, "&lt;")}</span>`;
      r.append(b); key.el = b; KEYS.set(key.code, key);
    }
    kbEl.append(r);
  });
  KEYS.get("KeyF").el.tabIndex = 0; // one tab stop for the whole keyboard
  // The label Keycord stores for a key (KeyNames.label): the layout's character for character
  // keys, English names for the rest. check.py keeps STORED in step with KeyNames.named.
  const STORED = { Enter: "Return", Escape: "Esc", Backspace: "Delete", Tab: "Tab", Space: "Space", CapsLock: "Caps Lock", ArrowRight: "→", ArrowLeft: "←", ArrowDown: "↓", ArrowUp: "↑" };
  const stored = (key) => STORED[key.code] || key.label;
  // Like the app, label character keys with the visitor's layout (AZERTY, QWERTZ, Dvorak) where the
  // browser says what it is. Fingers stay with the key's position, as in Ergonomics.
  if (navigator.keyboard && navigator.keyboard.getLayoutMap) navigator.keyboard.getLayoutMap().then((m) => {
    for (const key of KEYS.values()) {
      const c = key.ch != null && m.get(key.code);
      if (c && c.length === 1) { key.label = c.toUpperCase(); key.el.firstChild.textContent = key.label; key.el.setAttribute("aria-label", key.label); }
    }
    schedule(); if (!sortedOnce) lay();
  }).catch(() => {});
  // Where each finger rests (Ergonomics.Finger.home): thumbs sit on the space bar, 0.75u in from each end.
  const homeOf = {};
  [["lp", "KeyA"], ["lr", "KeyS"], ["lm", "KeyD"], ["li", "KeyF"], ["ri", "KeyJ"], ["rm", "KeyK"], ["rr", "KeyL"], ["rp", "Semicolon"]]
    .forEach(([f, c]) => { const kk = KEYS.get(c); homeOf[F[f]] = [kk.x, kk.y]; });
  const sp = KEYS.get("Space");
  homeOf[F.lt] = [sp.x - sp.w / 2 + 0.75, sp.y]; homeOf[F.rt] = [sp.x + sp.w / 2 - 0.75, sp.y];
  const travelMM = (key) => {
    if (key.code === "Space" || key.f == null) return 0;
    const [hx, hy] = homeOf[key.f];
    return 2 * Math.hypot(key.x - hx, key.y - hy) * UNIT_MM;
  };

  // ---------- Counting (only in this tab's memory) ----------
  const counts = new Map(), shortcuts = new Map(), log = [];
  let total = 0, travel = 0, rows = [0, 0, 0, 0, 0, 0];
  // Typing speed, as StatsRecorder: bursts of plain characters, closed after a 2 s pause,
  // rated only at 25+ characters over 5+ seconds; 5 characters make a word.
  const MIN_BURST_CHARS = 25, MIN_BURST_SECONDS = 5, BURST_GAP = 2;
  let burst = null, best = 0, lastWPM = null, wpmMsg = "wpmIdle";
  const isCharacter = (key) => key.ch != null || key.code === "Space";

  let sound = false, audio = null;
  const click = () => {
    if (!sound) return;
    audio ||= new AudioContext();
    const t = audio.currentTime, len = Math.floor(audio.sampleRate * 0.03);
    const buf = audio.createBuffer(1, len, audio.sampleRate), d = buf.getChannelData(0);
    for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, 4);
    const src = audio.createBufferSource(); src.buffer = buf;
    const bp = audio.createBiquadFilter(); bp.type = "bandpass"; bp.frequency.value = 2400 + Math.random() * 900; bp.Q.value = 0.9;
    const g = audio.createGain(); g.gain.value = 0.35;
    src.connect(bp).connect(g).connect(audio.destination); src.start(t);
    const o = audio.createOscillator(), og = audio.createGain();
    o.frequency.setValueAtTime(150, t); o.frequency.exponentialRampToValueAtTime(70, t + 0.05);
    og.gain.setValueAtTime(0.12, t); og.gain.exponentialRampToValueAtTime(0.001, t + 0.06);
    o.connect(og).connect(audio.destination); o.start(t); o.stop(t + 0.07);
  };

  const down = (key) => {
    const el = key.el;
    el.classList.add("is-down", "is-lit");
    clearTimeout(el._t); clearTimeout(el._l);
    el._t = setTimeout(() => el.classList.remove("is-down"), 260);
    el._l = setTimeout(() => el.classList.remove("is-lit"), 90);
  };
  const up = (key) => { clearTimeout(key.el._t); key.el.classList.remove("is-down"); };

  let sorting = false, sortedOnce = false;
  let demo = false; // true while the counts are the keyboard typing its own name
  const record = (code, mods, isDemo) => {
    const key = KEYS.get(code); if (!key) return false;
    if (demo && !isDemo) reset();
    down(key); if (!isDemo) click();
    total++; counts.set(code, (counts.get(code) || 0) + 1);
    travel += travelMM(key); rows[key.row]++;
    if (!isDemo) { log.push(code); if (log.length > 24) log.shift(); }
    const isMod = /^(Meta|Alt|Control|Shift)/.test(code);
    if (!isMod && (mods.ctrl || mods.alt || mods.meta)) {
      const label = (mods.ctrl ? "⌃" : "") + (mods.alt ? "⌥" : "") + (mods.shift ? "⇧" : "") + (mods.meta ? "⌘" : "") + stored(key);
      shortcuts.set(label, (shortcuts.get(label) || 0) + 1);
      key.el.classList.add("was-combo"); setTimeout(() => key.el.classList.remove("was-combo"), 900);
    } else if (isCharacter(key) && !isDemo) {
      const now = performance.now() / 1000;
      if (burst && now - burst.last <= BURST_GAP) { burst.last = now; burst.chars++; }
      else { closeBurst(true); burst = { start: now, last: now, chars: 1, keys: new Set() }; }
      burst.keys.add(key.el); key.el.classList.add("in-burst");
      wpmMsg = burst.chars >= MIN_BURST_CHARS ? "wpmPause" : "wpmGoing";
    }
    schedule();
    return true;
  };
  const closeBurst = (force) => {
    if (!burst) return;
    const now = performance.now() / 1000;
    if (!force && now - burst.last <= BURST_GAP) return;
    const secs = burst.last - burst.start;
    if (burst.chars >= MIN_BURST_CHARS && secs >= MIN_BURST_SECONDS) {
      lastWPM = Math.min(Math.floor((burst.chars / 5) / (secs / 60)), 250);
      best = Math.max(best, lastWPM); wpmMsg = "wpmIdle";
      $("[data-wpm-live]").textContent = fill(T.wpmRated, { n: fmt.format(lastWPM) });
      $("[data-burst]").classList.add("is-rated");
    } else wpmMsg = burst.chars >= MIN_BURST_CHARS ? "wpmShort" : "wpmIdle";
    for (const el of burst.keys) el.classList.remove("in-burst");
    burst = null; schedule();
  };
  setInterval(() => closeBurst(false), 250);

  // ---------- Pointer, on this page ----------
  const MM_PER_PX = 0.21; // a rough Mac point; the real app reads each display's size
  let cursorMM = 0, scrollMM = 0, clicks = 0, lastX = null, lastY = null, lastScroll = scrollY;
  const grid = new Array(640).fill(0), clicksEl = $("[data-clicks]");
  const buildGrid = () => { if (clicksEl.childElementCount < 2) { for (let i = 0; i < 640; i++) clicksEl.append(document.createElement("i")); schedule("clicks"); } };
  addEventListener("pointermove", (e) => {
    if (e.pointerType !== "mouse") return;
    if (lastX != null) cursorMM += Math.hypot(e.clientX - lastX, e.clientY - lastY) * MM_PER_PX;
    lastX = e.clientX; lastY = e.clientY; schedule("move");
  }, { passive: true });
  addEventListener("scroll", () => { scrollMM += Math.abs(scrollY - lastScroll) * MM_PER_PX; lastScroll = scrollY; schedule("move"); }, { passive: true });
  addEventListener("pointerdown", (e) => {
    clicks++;
    const c = Math.min(31, Math.floor(e.clientX / innerWidth * 32)), r = Math.min(19, Math.floor(e.clientY / innerHeight * 20));
    grid[r * 32 + c]++; schedule("clicks");
  }, { passive: true });
  const dist = (mm) => mm < 100 ? fill(T.travelMM, { x: fmt.format(Math.round(mm)) })
    : mm < 1000 ? fill(T.travelCM, { x: fmt.format(Math.round(mm / 10)) })
    : fill(T.travelM, { x: fmt2.format(mm / 1000) });

  // ---------- Painting, once per frame at most ----------
  // Keys repaint the keyboard and its readouts; clicks the grid; cursor and scroll only two
  // numbers, at most every 120 ms, so scrolling never pays for a full repaint.
  let queued = false, lastMove = 0, moveT = 0;
  const dirty = { keys: true, clicks: true, move: true };
  const schedule = (kind = "keys") => {
    dirty[kind] = true;
    if (kind === "move" && performance.now() - lastMove < 120) { if (!moveT) moveT = setTimeout(() => { moveT = 0; schedule("move"); }, 130); return; }
    if (!queued) { queued = true; requestAnimationFrame(paint); }
  };
  const kbd = (s) => `<kbd>${s.replace(/&/g, "&amp;").replace(/</g, "&lt;") || "␣"}</kbd>`;
  const paint = () => {
    queued = false;
    if (dirty.move) { dirty.move = false; lastMove = performance.now(); $("[data-cursor]").textContent = dist(cursorMM); $("[data-scroll]").textContent = dist(scrollMM); }
    if (dirty.clicks) {
      dirty.clicks = false;
      rolls("clicks", fmt.format(clicks));
      clicksEl.classList.toggle("has-clicks", clicks > 0);
      const gmax = Math.max(1, ...grid);
      if (clicksEl.childElementCount > 1) clicksEl.querySelectorAll("i").forEach((c, i) => { const v = grid[i]; if (v || c.style.length) c.style.setProperty("--c", v ? (0.3 + 0.7 * v / gmax).toFixed(2) : 0); });
      $("[data-dev-clicks]").textContent = fill(T.todayClicks, { n: fmt.format(clicks) });
    }
    if (!dirty.keys) return;
    dirty.keys = false;
    const max = Math.max(1, ...counts.values());
    for (const [code, key] of KEYS) {
      const n = counts.get(code) || 0, h = n ? 0.22 + 0.78 * n / max : 0;
      key.el.style.setProperty("--h", h.toFixed(3));
      key.el.classList.toggle("is-hot", h > 0.55);
    }
    const t = fmt.format(total);
    story.classList.toggle("is-demo", demo);
    rolls("total", t); rolls("total2", demo ? "0" : t); rolls("distinct", fmt.format(counts.size));
    const top = [...counts].sort((a, b) => b[1] - a[1]).slice(0, 6);
    $("[data-top]").innerHTML = top.length ? top.map(([c, n]) => `<li>${kbd(c === "Space" ? "Space" : KEYS.get(c).label)}<span>×${fmt.format(n)}</span></li>`).join("") : `<li><span>${T.pressesZero}</span></li>`;
    // Hands, as Ergonomics.load: thumbs and the space bar don't count toward left or right.
    let left = 0, right = 0;
    for (const [code, n] of counts) { const f = KEYS.get(code).f; if (f == null || f === 4 || f === 5) continue; if (f < 4) left += n; else right += n; }
    const share = left + right ? left / (left + right) : 0.5;
    $("[data-split]").style.setProperty("--l", `${Math.round(Math.min(.88, Math.max(.12, share)) * 100)}%`);
    $("[data-left]").textContent = left + right ? `${Math.round(share * 100)}%` : "–";
    $("[data-right]").textContent = left + right ? `${100 - Math.round(share * 100)}%` : "–";
    $("[data-travel]").textContent = dist(travel);
    const modelled = rows.reduce((a, b) => a + b, 0);
    $("[data-home]").textContent = modelled ? fill(T.home, { x: Math.round(rows[ROW_HOME] / modelled * 100) }) : "";
    // Speed
    const pips = $$("[data-burst] i"), n = burst ? Math.min(burst.chars, MIN_BURST_CHARS) : 0;
    if (burst) $("[data-burst]").classList.remove("is-rated");
    if (burst || !$("[data-burst]").classList.contains("is-rated")) pips.forEach((p, i) => p.classList.toggle("on", i < n));
    $("[data-wpm]").textContent = lastWPM == null ? "–" : fmt.format(lastWPM);
    $("[data-wpm-msg]").textContent = fill(T[wpmMsg], { n: burst ? burst.chars : 0 });
    $("[data-wpm-best]").textContent = best ? fill(T.wpmBest, { n: fmt.format(best) }) : "";
    // Shortcuts
    const sc = [...shortcuts].sort((a, b) => b[1] - a[1]).slice(0, 8);
    $("[data-short]").innerHTML = sc.length ? sc.map(([l, c]) => `<li>${kbd(l)}<span>×${fmt.format(c)}</span></li>`).join("") : `<li><span>${T.shortNone}</span></li>`;
    $("[data-dev-keys]").textContent = fill(T.todayKeys, { n: t });
  };

  // ---------- Input ----------
  let stageOn = true;
  new IntersectionObserver(([e]) => {
    stageOn = e.isIntersecting;
    if (stageOn) requestAnimationFrame(() => stage.classList.remove("is-quiet"));
  }, { threshold: 0.25 }).observe(stage);
  const held = new Set();
  let lastKeyAt = -1e9;
  addEventListener("keydown", (e) => {
    const t = e.target;
    if (t.closest && t.closest("input, textarea, select, [contenteditable]")) return; // a field, like Secure Input
    if (footOn) pressMark(e.key);
    if (!stageOn || e.repeat) return;
    const onKb = t instanceof Node && kbEl.contains(t);
    if (!onKb && t !== document.body && (e.code === "Space" || e.code === "Enter" || e.code === "Tab")) return;
    // Space scrolls the page as usual, unless you're on the keyboard or in the middle of typing.
    const typing = performance.now() - lastKeyAt < BURST_GAP * 1000;
    if (e.code === "Space" && !onKb && !typing) return;
    const ok = record(e.code, { ctrl: e.ctrlKey, alt: e.altKey, shift: e.shiftKey, meta: e.metaKey });
    if (ok) { held.add(e.code); lastKeyAt = performance.now(); }
    if (ok && (e.code === "Space" || (onKb && e.code !== "Tab")) && !e.metaKey) e.preventDefault();
  });
  addEventListener("keyup", (e) => { const key = KEYS.get(e.code); if (key) up(key); held.delete(e.code); if (e.key === "Meta") for (const c of held) { const kk = KEYS.get(c); if (kk) up(kk); } });
  // A mouse presses on the way down; a finger only when it lifts without having moved, so a
  // scroll that starts on the keyboard isn't a key press.
  const keyOf = (el) => { const b = el.closest && el.closest(".k"); return b && [...KEYS.values()].find((x) => x.el === b); };
  kbEl.addEventListener("pointerdown", (e) => {
    const key = keyOf(e.target); if (!key) return;
    kbEl._down = { key, x: e.clientX, y: e.clientY, touch: e.pointerType !== "mouse" };
    if (kbEl._down.touch) key.el.classList.add("is-down"); else record(key.code, {});
  });
  addEventListener("pointerup", (e) => {
    const d = kbEl._down; if (!d) return; kbEl._down = null;
    if (d.touch && Math.hypot(e.clientX - d.x, e.clientY - d.y) < 10 && keyOf(e.target) === d.key) record(d.key.code, {});
    up(d.key);
  });
  addEventListener("pointercancel", () => { if (kbEl._down) { up(kbEl._down.key); kbEl._down = null; } });
  kbEl.addEventListener("click", (e) => { if (e.detail === 0) { const b = e.target.closest(".k"); if (b) record([...KEYS.values()].find((x) => x.el === b).code, {}); } });
  function reset(all) {
    demo = false;
    counts.clear(); shortcuts.clear(); log.length = 0; total = 0; travel = 0; rows = [0, 0, 0, 0, 0, 0];
    burst = null; best = 0; lastWPM = null; wpmMsg = "wpmIdle";
    if (all) { clicks = 0; grid.fill(0); cursorMM = 0; scrollMM = 0; schedule("clicks"); schedule("move"); }
    $$(".in-burst").forEach((el) => el.classList.remove("in-burst")); $("[data-burst]").classList.remove("is-rated");
    schedule();
  }
  $("[data-clear]").addEventListener("click", () => reset(true));
  const soundBtn = $("[data-sound]");
  soundBtn.addEventListener("click", () => {
    sound = !sound; soundBtn.setAttribute("aria-pressed", sound);
    $("[data-sound-state]").textContent = sound ? T.soundOn : T.soundOff;
    if (sound) { audio ||= new AudioContext(); audio.resume(); click(); }
  });

  // The keyboard says hello: it types its own name, so every view has something to show.
  // Those seven presses are a demo; the visitor's first real key clears them.
  demo = true; story.classList.add("is-demo"); // labelled from the first frame, so nothing moves when it fills
  setTimeout(() => {
    if (total || !demo) return;
    [..."KEYCORD"].forEach((c, i) => setTimeout(() => { if (demo) record("Key" + c, {}, true); }, reduce ? 0 : i * 115));
  }, reduce ? 0 : 1000);

  // The menu bar clock: your own time, as on a Mac.
  const clockEl = $("[data-clock]"), clockFmt = new Intl.DateTimeFormat(lang, { weekday: "short", hour: "numeric", minute: "2-digit" });
  const tick = () => { clockEl.textContent = clockFmt.format(new Date()); };
  tick(); setInterval(tick, 15000);

  // ---------- Chapters: whichever crosses the middle of the screen sets the view ----------
  root.classList.add("story-live");
  const chapters = $$(".ch"), jumps = $$("[data-jump]");
  let mode = null, switchT = 0;
  const setMode = (m) => {
    if (m === mode) return;
    mode = m;
    if (!stageOn) stage.classList.add("is-quiet"); // off screen: change the view without animating 76 keys
    stage.dataset.mode = m;
    if (m === "pointer" || m === "shortcuts") buildGrid();
    kbEl.inert = m === "pointer";
    stage.classList.add("is-switching"); clearTimeout(switchT);
    switchT = setTimeout(() => stage.classList.remove("is-switching"), 900);
    chapters.forEach((c) => c.classList.toggle("is-on", c.dataset.ch === m));
    jumps.forEach((j) => (j.dataset.jump === m ? j.setAttribute("aria-current", "true") : j.removeAttribute("aria-current")));
  };
  const chIO = new IntersectionObserver((entries) => {
    for (const e of entries) if (e.isIntersecting) setMode(e.target.dataset.ch);
  }, { rootMargin: "-48% 0px -48% 0px" });
  chapters.forEach((c) => chIO.observe(c));
  setMode("heat");

  // ---------- The app window: tabs ----------
  const appTabs = $$("[data-app-tab]");
  const showApp = (n, focus) => appTabs.forEach((t, i) => {
    const on = i === n; t.setAttribute("aria-selected", on); t.tabIndex = on ? 0 : -1;
    $("#" + t.getAttribute("aria-controls")).hidden = !on;
    if (on && focus) t.focus();
  });
  appTabs.forEach((t, i) => {
    t.addEventListener("click", () => showApp(i));
    t.addEventListener("keydown", (e) => {
      const d = e.key === "ArrowRight" ? 1 : e.key === "ArrowLeft" ? -1 : 0;
      if (d) { e.preventDefault(); showApp((i + d + appTabs.length) % appTabs.length, true); }
    });
  });

  // ---------- Privacy: the order goes, the totals stay ----------
  const seqEl = $("[data-seq]"), pilesEl = $("[data-piles]"), goBtn = $("[data-sort-go]"), goneEl = $("[data-gone]"), noteEl = $("[data-sort-note]");
  const goLabel = goBtn.firstElementChild.textContent;
  const sampleCodes = [...T.sample].map((c) => (c === " " ? "Space" : "Key" + c));
  const labelOf = (code) => (code === "Space" ? T.space : KEYS.get(code)?.label || code);
  function lay() {
    const mine = log.length >= 4;
    const codes = mine ? [...log] : sampleCodes;
    noteEl.textContent = mine ? noteEl.dataset.mine : noteEl.dataset.sample;
    seqEl.innerHTML = codes.map((c) => `<span class="sk${c === "Space" ? " sk--wide" : ""}" data-c="${c}">${labelOf(c)}</span>`).join("");
    pilesEl.innerHTML = ""; goneEl.textContent = "";
    return codes;
  }
  const sortIt = async () => {
    if (sorting) return; sorting = true; sortedOnce = true;
    const codes = lay();
    const order = [], piles = new Map();
    for (const c of codes) if (!order.includes(c)) order.push(c);
    const tally = new Map(); for (const c of codes) tally.set(c, (tally.get(c) || 0) + 1);
    order.sort((a, b) => tally.get(b) - tally.get(a));
    for (const c of order) {
      const p = document.createElement("span"); p.className = "sk" + (c === "Space" ? " sk--wide" : "");
      p.innerHTML = `${labelOf(c)}<small>×0</small>`; p.style.opacity = 0; pilesEl.append(p); piles.set(c, { el: p, n: 0 });
    }
    const keys = [...seqEl.children];
    await new Promise((r) => setTimeout(r, reduce ? 0 : 500));
    await Promise.all(keys.map((el, i) => new Promise((res) => {
      const pile = piles.get(el.dataset.c);
      const land = () => { pile.n++; pile.el.style.opacity = 1; pile.el.querySelector("small").textContent = "×" + pile.n; el.style.visibility = "hidden"; res(); };
      if (reduce) { land(); return; }
      const a = el.getBoundingClientRect(), b = pile.el.getBoundingClientRect();
      el.animate([{ transform: "none" }, { transform: `translate(${b.left - a.left}px, ${b.top - a.top}px)` }],
        { duration: 760, delay: i * 55, easing: "cubic-bezier(.16,1,.3,1)", fill: "forwards" }).finished.then(land);
    })));
    goneEl.textContent = goneEl.dataset.text; goBtn.firstElementChild.textContent = goBtn.dataset.again; sorting = false;
  };
  goBtn.addEventListener("click", () => { goBtn.firstElementChild.textContent = goLabel; sortIt(); });
  lay();
  new IntersectionObserver(([e], o) => { if (e.isIntersecting && !sortedOnce) { o.disconnect(); sortIt(); } }, { threshold: 0.6 }).observe($("[data-sort]"));

  // ---------- Care: each key opens what it does ----------
  for (const b of $$(".ck__key")) b.addEventListener("click", () => {
    const open = b.getAttribute("aria-expanded") !== "true";
    b.setAttribute("aria-expanded", open); $("#" + b.getAttribute("aria-controls")).hidden = !open;
  });

  // ---------- Press depth: hold the key ----------
  const depth = $("[data-depth]"), dKey = $("[data-depth-key]"), dRead = $("[data-depth-read]"), dState = $("[data-depth-state]");
  let dVal = 0, dRaf = 0, dHeld = false, dT0 = 0;
  const dPaint = () => {
    depth.style.setProperty("--d", dVal.toFixed(3));
    dRead.textContent = fill(T.depthMM, { x: fmt1.format(dVal * 4) });
    depth.classList.toggle("is-bottom", dVal >= 0.999);
    dState.textContent = dVal >= 0.999 ? dState.dataset.bottom : "";
  };
  const dLoop = (t) => {
    if (dHeld) dVal = Math.min(1, 1 - Math.pow(1 - Math.min(1, (t - dT0) / 1400), 2.2));
    else dVal = Math.max(0, dVal - 0.12);
    dPaint();
    if (dHeld || dVal > 0) dRaf = requestAnimationFrame(dLoop);
  };
  const dDown = (e) => { e.preventDefault(); if (dHeld) return; dHeld = true; dT0 = performance.now(); cancelAnimationFrame(dRaf); dRaf = requestAnimationFrame(dLoop); };
  const dUp = () => { if (!dHeld) return; dHeld = false; };
  dKey.addEventListener("pointerdown", (e) => { dKey.setPointerCapture?.(e.pointerId); dDown(e); });
  addEventListener("pointerup", dUp); addEventListener("pointercancel", dUp);
  addEventListener("blur", dUp); dKey.addEventListener("blur", dUp);
  dKey.addEventListener("keydown", (e) => { if ((e.key === " " || e.key === "Enter") && !e.repeat) dDown(e); });
  addEventListener("keyup", (e) => { if (e.key === " " || e.key === "Enter") dUp(); });
  dKey.addEventListener("contextmenu", (e) => e.preventDefault());
  dPaint();

  // ---------- Remap: ⌘ and ⌥ trade places ----------
  const swap = $("[data-swap]");
  $("[data-swap-go]").addEventListener("click", () => {
    const [a, b] = [...swap.children];
    const ra = a.getBoundingClientRect(), rb = b.getBoundingClientRect();
    swap.insertBefore(b, a);
    const btn = $("[data-swap-go]"); btn.setAttribute("aria-pressed", btn.getAttribute("aria-pressed") !== "true");
    if (reduce) return;
    const na = a.getBoundingClientRect(), nb = b.getBoundingClientRect();
    a.animate([{ transform: `translate(${ra.left - na.left}px, 0)` }, { transform: "translate(0, -18px)", offset: 0.5 }, { transform: "none" }], { duration: 560, easing: "cubic-bezier(.22,1,.36,1)" });
    b.animate([{ transform: `translate(${rb.left - nb.left}px, 0)` }, { transform: "translate(0, 18px)", offset: 0.5 }, { transform: "none" }], { duration: 560, easing: "cubic-bezier(.22,1,.36,1)" });
  });

  // ---------- Does it know my keyboard? ----------
  const brands = JSON.parse($("[data-brand-data]").textContent);
  const tbody = $("[data-brands]"), empty = $("[data-empty]"), input = $("[data-search]");
  const FIRST = ["Wooting", "Keychron", "Logitech", "Apple", "Razer", "Corsair", "HHKB (PFU)", "ZSA", "NuPhy", "Akko", "MonsGeek", "Ducky"];
  const esc = (s) => s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);
  const row = (b, i) => {
    const how = b.vendor && b.product ? T.howBoth : b.vendor ? T.howVendor : T.howProduct;
    return `<tr style="--i:${i}"><td>${esc(b.name)}</td><td>${how}</td><td>${esc(b.sources.length ? b.sources.join(", ") : "–")}</td></tr>`;
  };
  const list = (q) => {
    q = q.trim().toLowerCase();
    const shown = !q ? FIRST.map((n) => brands.find((b) => b.name === n)).filter(Boolean)
      : brands.filter((b) => [b.name, ...(b.aliases || []), ...(b.models || [])].some((x) => x.toLowerCase().includes(q))).slice(0, 14);
    tbody.innerHTML = shown.map(row).join("") + (!q ? `<tr style="--i:${shown.length}"><td colspan="3">${fill(T.more, { n: brands.length - shown.length })}</td></tr>` : "");
    empty.hidden = shown.length > 0;
  };
  input.addEventListener("input", () => list(input.value));
  list("");

  // ---------- Install: download or Homebrew ----------
  const tabs = $$("[data-tab]");
  const pick = (name, focus) => tabs.forEach((t) => {
    const on = t.dataset.tab === name;
    t.setAttribute("aria-selected", on); t.tabIndex = on ? 0 : -1;
    $("#" + t.getAttribute("aria-controls")).hidden = !on;
    if (on && focus) t.focus();
  });
  tabs.forEach((t, i) => {
    t.addEventListener("click", () => pick(t.dataset.tab));
    t.addEventListener("keydown", (e) => { if (e.key === "ArrowRight" || e.key === "ArrowLeft") { e.preventDefault(); pick(tabs[(i + 1) % 2].dataset.tab, true); } });
  });
  for (const a of $$("[data-pane]")) a.addEventListener("click", () => pick(a.dataset.pane));
  const copy = $("[data-copy]");
  copy.addEventListener("click", async () => {
    const label = copy.firstElementChild, was = label.textContent;
    try { await navigator.clipboard.writeText($("[data-brew]").textContent); label.textContent = copy.dataset.copied; }
    catch { getSelection().selectAllChildren($("[data-brew]")); }
    setTimeout(() => (label.textContent = was), 1800);
  });

  // ---------- FAQ: one open at a time, where <details name> isn't supported ----------
  const qs = $$(".q");
  qs.forEach((d) => d.addEventListener("toggle", () => { if (d.open) qs.forEach((o) => { if (o !== d) o.open = false; }); }));

  // ---------- The footer's name: keys you can press ----------
  const mark = $("[data-mark]"), letters = [...mark.children];
  let footOn = false;
  const tap = (el, delay = 0) => setTimeout(() => { el.classList.add("is-down"); setTimeout(() => el.classList.remove("is-down"), 150); }, delay);
  const pressMark = (ch) => letters.forEach((el) => { if (el.firstChild.dataset.l === String(ch).toUpperCase()) tap(el); });
  new IntersectionObserver(([e]) => {
    footOn = e.isIntersecting;
    if (footOn && !reduce && !mark.dataset.waved) { mark.dataset.waved = "1"; letters.forEach((el, i) => tap(el, 200 + i * 80)); }
  }, { threshold: 0.5 }).observe(mark);
  letters.forEach((el) => el.addEventListener("pointerdown", () => tap(el)));

  paint();
})();
