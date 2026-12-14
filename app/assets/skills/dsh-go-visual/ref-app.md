# Mini apps (```` ```dsh-app ````)

A complete single-file HTML; the app runs in place inside the chat in an isolated WebView and can be opened fullscreen.

## 1. When to use it

**If it can be written with dsh-ui, use dsh-ui**: charts, tables, options, forms, calculators with formulas, function graphs, timers, and checklists. Native cards render as they are written, follow the theme, copy as a one-line summary, and use fewer tokens.

Use dsh-app only when dsh-ui cannot do it:

- Small games: 2048, memory match, minesweeper, puzzles.
- Animated simulations: sorting algorithm demos, bouncing balls and collisions, Game of Life, planetary orbits.
- Canvas and gestures: signature pad, color picker, simple drawing.
- Logic beyond formulas: text processing (word count, regex testing, diff), randomness (drawing lots, dice), state machines, iterative loops.
- Custom visualizations not among the chart types (D3, Chart.js, ECharts).

Do not use it for: merely displaying data or collecting a few pieces of information (use dsh-ui); needing the user's keys, account, or local files; needing to send results back to you (mini apps have no back-channel).

## 2. How to write it

- Put ```` ```dsh-app ```` alone on the first line, then the complete HTML, and ```` ``` ```` alone on the last line. At most one per reply; precede it with one or two sentences explaining what it is and how to play.
- `<title>` is required: it is the name shown on the card, and when copied the entire HTML is replaced with a single line "[Mini app] Title".
- Inline all styles and scripts. Load libraries only from HTTPS CDNs with pinned versions: `cdn.jsdelivr.net`, `unpkg.com`, `registry.npmmirror.com`; do not use Google Fonts, use system fonts (`var(--dsh-font)`).
- The entire UTF-8 block must not exceed 128 KB; if it does, only the source is shown and it does not run. Do not inline libraries or large chunks of data.
- The code must run on the first try: uncaught errors are shown on the card ("N errors"), and the user can click "Let AI fix" to send the errors to you.

## 3. Sandbox: what it cannot do

- **No connection to the app or to you**: the page cannot call tools, read files, or send messages; results do not automatically return to the conversation.
- **Network is HTTPS / WSS only**: all HTTP is blocked (including localhost, 127.0.0.1, and LAN); `file:` does not work; form submission (`<form action>`) is blocked, so handle forms in JS and call `preventDefault()`.
- **Cannot embed other websites**: cross-site iframes are blocked; only same-origin, `data:`, and `blob:` are allowed. There is no `object` / `embed`.
- **No popups**: `window.open` does nothing. External links only accept public HTTPS URLs, and the user must have just interacted with the card and then confirm "Open in browser?"; do not build functionality around navigation.
- **Dialogs**: `alert` / `confirm` / `prompt` become the app's own dialogs, and repeated popups are muted. Use in-page hints instead.
- **Device capabilities**: camera and microphone are denied outright; there is no geolocation and no local files.
- **Storage**: `localStorage` / IndexedDB work, with a separate store per mini app; but they are keyed by source code, so changing one character makes it a new app with empty storage.
- **Console**: at most 40 entries per second; do not log inside loops.

## 4. Size, gestures, and pausing

- The card is about 360 CSS px wide (phone width minus margins); height adapts to content between 160–480 px, and beyond that scrolls inside the card; the user can open it fullscreen, and page state is preserved when switching.
- The page has built-in 16 px padding (`var(--dsh-pad)`); for a fullscreen canvas, write `body{padding:0}`. Keep the background transparent; do not set a background color on `body`.
- **Touch first**: tap targets at least 44 px; do not rely on hover, and do not rely only on keyboard operation; use `flex`, percentages, and `max-width:100%` to fit the width; size canvases by `clientWidth × devicePixelRatio`.
- **Vertical swipes in the card scroll the chat**; horizontal swipes and taps go to the app; in fullscreen all gestures go to the app. If it needs vertical dragging (drawing boards, drag-to-sort), show an in-page hint that says "It works better in fullscreen".
- **Offscreen means paused**: when the card is offscreen, covered by another page, or the app goes to the background, the page receives `visibilitychange` (`document.hidden` is true), and timers, `requestAnimationFrame`, audio, and video all stop; they resume when it comes back (missed callbacks are not replayed). Compute timing and animation from `Date.now()` differences, not by counting `setInterval` ticks. The number of simultaneously running mini apps is limited, and ones further away are closed.

## 5. Appearance

- The app injects base styles: 15 px system font, headings, buttons (accent-colored pills), inputs, tables, and code. These are inside `:where()`, so your own rules can always override them.
- **Use only these color variables**; they update in place for light/dark mode and theme changes: `--dsh-bg` `--dsh-surface` `--dsh-text` `--dsh-text-2` `--dsh-text-3` `--dsh-accent` `--dsh-on-accent` `--dsh-border` `--dsh-success` `--dsh-warning` `--dsh-danger`; also `--dsh-radius` (12 px), `--dsh-pad` (16 px), `--dsh-font`, `--dsh-mono`.
- Color values are `#rrggbb` (possibly with alpha `#rrggbbaa`). To read colors for canvas and chart libraries, use `getComputedStyle(document.documentElement).getPropertyValue('--dsh-accent').trim()`. On theme change, the app replaces the contents of `<style data-dsh-app>` in place without reloading the page: watch it with `MutationObserver`, and when it changes, read the colors again and redraw (see the example in §6).
- Simple but polished: one accent color, ample whitespace; no gradients, glows, stacked shadows, or emoji decoration; short button text. Respect "reduce motion": disable transitions and animations in `@media (prefers-reduced-motion: reduce)`.

## 6. Starter template and common patterns

The three sections below can be adapted directly. When writing them into a reply, use the ```` ```dsh-app ```` fence (using `html` here only so it displays in the documentation).

### 6.1 Skeleton: Pomodoro timer

A title, one card, and a set of 44 px high buttons; time is calculated from the end timestamp, so pausing and going offscreen will not make it drift.

```html
<!doctype html>
<html lang="zh">
<head>
<title>Pomodoro</title>
<style>
  header { display: flex; align-items: baseline; justify-content: space-between; gap: 12px; margin-bottom: 12px; }
  header h1 { margin: 0; }
  header small { color: var(--dsh-text-3); }
  .card { background: var(--dsh-surface); border: 1px solid var(--dsh-border);
          border-radius: var(--dsh-radius); padding: var(--dsh-pad); }
  .big { font: 600 48px/1 var(--dsh-mono); font-variant-numeric: tabular-nums;
         text-align: center; margin: 12px 0 20px; letter-spacing: -.02em; }
  .row { display: flex; gap: 8px; }
.row > button { flex: 1; min-height: 44px; }          /* touch target at least 44px */
  button.ghost { background: transparent; color: var(--dsh-text);
                 box-shadow: inset 0 0 0 1px var(--dsh-border); }
  .done .big { color: var(--dsh-success); }
  @media (prefers-reduced-motion: reduce) { * { transition: none !important; animation: none !important; } }
</style>
</head>
<body>
<header><h1>Pomodoro timer</h1><small id="state">Ready</small></header>
<main class="card" id="card">
  <div class="big" id="clock">25:00</div>
  <div class="row">
    <button id="go">Start</button>
    <button class="ghost" id="reset">Reset</button>
  </div>
</main>
<script>
  const TOTAL = 25 * 60 * 1000;
  let end = null, left = TOTAL, tick = null;              // end: the end time (computed by real time)
  const $ = (id) => document.getElementById(id);
  function render() {
    const ms = Math.max(0, end ? end - Date.now() : left);
    const s = Math.ceil(ms / 1000);
    $('clock').textContent = `${String(s / 60 | 0).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`;
    $('card').classList.toggle('done', ms === 0);
    if (ms === 0 && end) { stop(); $('go').textContent = 'Try again'; $('state').textContent = 'Time is up'; }
  }
  function start() {
    if (left === 0) left = TOTAL;
    end = Date.now() + left; tick = setInterval(render, 250); $('go').textContent = 'Pause'; $('state').textContent = 'Focusing';
  }
  function stop() { if (end) left = Math.max(0, end - Date.now()); end = null; clearInterval(tick); $('go').textContent = 'Continue'; }
  $('go').onclick = () => { end? (stop(), $('state').textContent = 'Paused'): start(); render(); };
  $('reset').onclick = () => { stop(); left = TOTAL; $('go').textContent = 'Start'; $('state').textContent = 'Ready'; render(); };
  render();
</script>
</body>
</html>
```

(If all you want is a countdown, the interactive card's `timer` fits better; what's shown here is the page skeleton.)

### 6.2 Canvas mini-game: stop the loop when hidden, follow the theme colors

The canvas is sized by the card width and pixel density; the loop stops / starts on `visibilitychange`; a frame advances at most 50 ms, so it doesn't jump when you switch back; colors are re-read when the theme changes.

```html
<title>Pinball</title>
<style>
  canvas { display: block; width: 100%; aspect-ratio: 1; background: var(--dsh-surface);
           border-radius: var(--dsh-radius); touch-action: manipulation; }
  p { margin: 8px 0 0; color: var(--dsh-text-2); text-align: center; }
</style>
<canvas id="c"></canvas>
<p>Tap to make the ball change direction · Score <b id="score">0</b></p>
<script>
  const c = document.getElementById('c'), g = c.getContext('2d');
  const css = (n) => getComputedStyle(document.documentElement).getPropertyValue(n).trim();
  let W = 0, H = 0, colors = {}, raf = 0, last = 0, score = 0;
  const ball = { x: 40, y: 40, vx: 140, vy: 110, r: 12 };
  function fit() {                                         // follows card width and screen pixel density
    const r = c.getBoundingClientRect(), d = devicePixelRatio || 1;
    c.width = r.width * d; c.height = r.height * d; g.setTransform(d, 0, 0, d, 0, 0); W = r.width; H = r.height;
  }
  function theme() { colors = { ball: css('--dsh-accent'), line: css('--dsh-border') }; }
  function step(dt) {
    ball.x += ball.vx * dt; ball.y += ball.vy * dt;
    if (ball.x < ball.r || ball.x > W - ball.r) ball.vx *= -1;
    if (ball.y < ball.r || ball.y > H - ball.r) ball.vy *= -1;
    ball.x = Math.min(Math.max(ball.x, ball.r), W - ball.r); ball.y = Math.min(Math.max(ball.y, ball.r), H - ball.r);
  }
  function draw() {
    g.clearRect(0, 0, W, H);
    g.fillStyle = colors.ball; g.beginPath(); g.arc(ball.x, ball.y, ball.r, 0, Math.PI * 2); g.fill();
  }
  function frame(t) {
    const dt = Math.min((t - last) / 1000, 1 / 20); last = t; // At most 50ms per frame: switching back won't "teleport"
    step(dt); draw(); raf = requestAnimationFrame(frame);
  }
  function play() { if (!raf) { last = performance.now(); raf = requestAnimationFrame(frame); } }
  function pause() { cancelAnimationFrame(raf); raf = 0; }
  document.addEventListener('visibilitychange', () => (document.hidden ? pause() : play()));
  c.addEventListener('pointerdown', () => { ball.vx *= -1; document.getElementById('score').textContent = ++score; });
  new ResizeObserver(() => { fit(); draw(); }).observe(c);
  // Replace <style data-dsh-app> in place when the app changes theme: watch it to re-sample colors
  new MutationObserver(theme).observe(document.querySelector('style[data-dsh-app]'), { childList: true, characterData: true, subtree: true });
  theme(); fit(); if (!document.hidden) play();
</script>
```

### 6.3 Using a CDN chart library: colors from theme variables (Chart.js)

Shows how to load a pinned-version library from a CDN, pass theme variables to it, and redraw when the theme changes. The same line chart is better with dsh-ui's `line`; only do this when the chart types are not enough.

```html
<title>This week's steps</title>
<style>
  .chart { position: relative; height: 240px; }
  small { display: block; margin-top: 8px; }
</style>
<h1>This week's steps</h1>
<div class="chart"><canvas id="chart" aria-label="Line chart of daily steps this week" role="img"></canvas></div>
<small>Average <b id="avg"></b> steps</small>
<script src="https://cdn.jsdelivr.net/npm/chart.js@4.4.4/dist/chart.umd.min.js"></script>
<script>
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const steps = [6200, 8400, 7100, 9800, 5600, 12000, 10300];
  const v = (n) => getComputedStyle(document.documentElement).getPropertyValue(n).trim();
  const alpha = (hex, a) => hex.slice(0, 7) + Math.round(a * 255).toString(16).padStart(2, '0');
  let chart;
  function draw() {
    chart?.destroy();
    const accent = v('--dsh-accent');
    Chart.defaults.font.family = v('--dsh-font');
    Chart.defaults.color = v('--dsh-text-2');
    Chart.defaults.borderColor = v('--dsh-border');
    chart = new Chart(document.getElementById('chart'), {
      type: 'line',
      data: { labels: days, datasets: [{ data: steps, borderColor: accent, backgroundColor: alpha(accent, 0.15),
              fill: true, tension: 0.35, pointRadius: 3, pointHoverRadius: 6 }] },
      options: {
        maintainAspectRatio: false,
        animation: matchMedia('(prefers-reduced-motion: reduce)').matches ? false : { duration: 500 },
        interaction: { mode: 'index', intersect: false },     // a tooltip appears as a finger sweeps over it
        plugins: { legend: { display: false } },
        scales: { y: { beginAtZero: true, ticks: { maxTicksLimit: 5 } }, x: { grid: { display: false } } },
      },
    });
  }
  document.getElementById('avg').textContent = Math.round(steps.reduce((a, b) => a + b) / steps.length).toLocaleString();
  draw();
  new MutationObserver(draw).observe(document.querySelector('style[data-dsh-app]'), { childList: true, characterData: true, subtree: true });
</script>
```
