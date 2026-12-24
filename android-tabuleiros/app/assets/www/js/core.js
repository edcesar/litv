// Base do app: rede (pela ponte nativa do Android), teclas, som, preferências e utilidades.
'use strict';

const App = {};

// ---------- Rede ----------
// No Android TV, a rede passa pelo app nativo (window.Native), que não tem as
// restrições de CORS do WebView. No navegador do PC (desenvolvimento), usa o
// proxy do servidor de testes (dev/server.mjs).

const Net = {
  seq: 0,
  pending: new Map(),

  get(url, headers = {}) {
    if (window.Native && window.Native.fetch) {
      return new Promise((resolve) => {
        const id = 'r' + (++Net.seq);
        Net.pending.set(id, resolve);
        window.Native.fetch(id, url, JSON.stringify(headers));
      });
    }
    const q = '/proxy?url=' + encodeURIComponent(url) + '&headers=' + encodeURIComponent(JSON.stringify(headers));
    return fetch(q).then(async (r) => ({ status: r.status, body: await r.text() }))
      .catch((e) => ({ status: 0, body: String(e) }));
  },

  async json(url, accept = 'application/json') {
    const r = await Net.get(url, { Accept: accept });
    if (r.status !== 200) return null;
    try { return JSON.parse(r.body); } catch (e) { return null; }
  },

  async text(url, accept) {
    const r = await Net.get(url, accept ? { Accept: accept } : {});
    return r.status === 200 ? r.body : null;
  },

  async ndjson(url) {
    const text = await Net.text(url, 'application/x-ndjson');
    if (text === null) return null;
    const list = [];
    for (const line of text.split('\n')) {
      if (!line.trim()) continue;
      try { list.push(JSON.parse(line)); } catch (e) { /* linha incompleta */ }
    }
    return list;
  },
};

window.nativeFetchDone = (id, status, body) => {
  const resolve = Net.pending.get(id);
  if (!resolve) return;
  Net.pending.delete(id);
  resolve({ status, body });
};

// ---------- WebSocket (ponte nativa ou WebSocket do navegador) ----------

const Sockets = { seq: 0, handlers: new Map() };

function openSocket(url, headers, on) {
  const id = 's' + (++Sockets.seq);
  if (window.Native && window.Native.wsOpen) {
    Sockets.handlers.set(id, on);
    window.Native.wsOpen(id, url, JSON.stringify(headers || {}));
    return {
      send: (text) => window.Native.wsSend(id, text),
      close: () => { Sockets.handlers.delete(id); window.Native.wsClose(id); },
    };
  }
  let ws;
  try { ws = new WebSocket(url); } catch (e) { setTimeout(() => on('error', String(e))); return { send() {}, close() {} }; }
  ws.onopen = () => on('open', '');
  ws.onmessage = (e) => on('message', e.data);
  ws.onclose = () => on('close', '');
  ws.onerror = () => on('error', '');
  return { send: (t) => ws.readyState === 1 && ws.send(t), close: () => { ws.onclose = null; ws.close(); } };
}

window.nativeWs = (id, type, data) => {
  const on = Sockets.handlers.get(id);
  if (on) on(type, data);
  if (type === 'close' || type === 'error') Sockets.handlers.delete(id);
};

// ---------- Preferências ----------

const Prefs = {
  get(key, fallback) {
    try { const v = localStorage.getItem('tabuleiros.' + key); return v === null ? fallback : JSON.parse(v); } catch (e) { return fallback; }
  },
  set(key, value) {
    try { localStorage.setItem('tabuleiros.' + key, JSON.stringify(value)); } catch (e) { /* sem armazenamento */ }
  },
};

// ---------- Som dos lances ----------

const Sound = {
  on: Prefs.get('sound', true),
  cache: {},
  play(name) {
    if (!Sound.on) return;
    let pool = Sound.cache[name];
    if (!pool) pool = Sound.cache[name] = [0, 1, 2].map(() => new Audio('snd/' + name + '.wav'));
    const a = pool.find((x) => x.paused || x.ended) || pool[0];
    try { a.currentTime = 0; a.play().catch(() => {}); } catch (e) { /* sem áudio */ }
  },
  toggle() {
    Sound.on = !Sound.on;
    Prefs.set('sound', Sound.on);
    toast('Som dos lances: ' + (Sound.on ? 'ligado' : 'desligado'));
    document.dispatchEvent(new Event('soundchange'));
  },
  label() { return Sound.on ? 'Som: ligado' : 'Som: desligado'; },
};

// ---------- Utilidades de DOM ----------

function el(tag, attrs = {}, children = []) {
  const node = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (k === 'class') node.className = v;
    else if (k === 'text') node.textContent = v;
    else if (k === 'style' && typeof v === 'object') Object.assign(node.style, v);
    else node.setAttribute(k, v);
  }
  for (const c of [].concat(children)) if (c) node.appendChild(typeof c === 'string' ? document.createTextNode(c) : c);
  return node;
}

let toastTimer = null;
function toast(text) {
  const t = document.getElementById('toast');
  t.textContent = text;
  t.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => t.classList.remove('show'), 2000);
}

function sleep(ms) { return new Promise((r) => setTimeout(r, ms)); }

// Tira emojis e símbolos que a fonte da TV pode não ter
function stripSymbols(text) {
  return String(text || '')
    .replace(/[\u{1F000}-\u{1FAFF}\u{2190}-\u{2BFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}\u{E000}-\u{F8FF}]/gu, '')
    .replace(/[ \t]{2,}/g, ' ')
    .trim();
}

function formatClock(seconds) {
  if (seconds < 0) seconds = 0;
  const total = Math.floor(seconds);
  const mins = Math.floor(total / 60);
  const secs = total % 60;
  let text = mins + ':' + (secs < 10 ? '0' : '') + secs;
  if (seconds < 10) text += '.' + Math.floor((seconds - total) * 10);
  return text;
}

function formatDate(ms) {
  if (!ms) return '?';
  const d = new Date(ms);
  return String(d.getDate()).padStart(2, '0') + '/' + String(d.getMonth() + 1).padStart(2, '0') + '/' + d.getFullYear();
}

function otherColor(c) { return c === 'white' ? 'black' : 'white'; }

// "23. 28x19" para as brancas, "23... 14x23" para as pretas
function moveLabel(entry) {
  if (entry.pending) return 'Lance mais recente';
  const number = Math.floor((entry.ply + 1) / 2);
  return entry.ply % 2 === 1 ? number + '. ' + entry.san : number + '... ' + entry.san;
}

function resultText(status, winner) {
  if (winner === 'white') return 'Brancas vencem';
  if (winner === 'black') return 'Pretas vencem';
  if (status === 'draw' || status === 'stalemate') return 'Empate';
  if (status === 'aborted' || status === 'nostart' || status === 'noStart') return 'Cancelada';
  return 'Encerrada';
}

function isPlaying(status) { return status === 'started' || status === 'created'; }

// ---------- Controle remoto ----------
// Teclas viram nomes: up, down, left, right, OK, back, menu, play, fastforward, rewind.

const Keys = {
  handler: null,
  map: { ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right', Enter: 'OK', ' ': 'OK',
         Escape: 'back', Backspace: 'back', BrowserBack: 'back', GoBack: 'back', m: 'menu', ContextMenu: 'menu',
         MediaPlayPause: 'play', MediaFastForward: 'fastforward', MediaRewind: 'rewind' },
  dispatch(key) {
    if (key === 'menu') { Sound.toggle(); return true; }
    return Keys.handler ? Keys.handler(key) : false;
  },
};

document.addEventListener('keydown', (e) => {
  const key = Keys.map[e.key];
  if (!key) return;
  e.preventDefault();
  const handled = Keys.dispatch(key);
  if (!handled && key === 'back' && window.Native && window.Native.exit) window.Native.exit();
});

// Botão Voltar do Android TV (o app nativo pergunta à página)
window.onNativeBack = () => {
  const handled = Keys.dispatch('back');
  if (!handled && window.Native && window.Native.exit) window.Native.exit();
  return true;
};
window.onNativeKey = (key) => Keys.dispatch(key);

// ---------- Tela de 1920x1080 escalada para qualquer resolução ----------

function fitStage() {
  const stage = document.getElementById('stage');
  const scale = Math.min(window.innerWidth / 1920, window.innerHeight / 1080);
  stage.style.transform = 'scale(' + scale + ')';
  stage.style.left = Math.round((window.innerWidth - 1920 * scale) / 2) + 'px';
  stage.style.top = Math.round((window.innerHeight - 1080 * scale) / 2) + 'px';
}
window.addEventListener('resize', fitStage);
