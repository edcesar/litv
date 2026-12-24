// Lidraughts (damas): ao vivo, problemas e estudos. Mesmas fontes do app da Roku.
'use strict';

const Lidraughts = (() => {
  const BASE = 'https://lidraughts.org';
  const VND = 'application/vnd.lidraughts.v1+json';

  const variants = { standard: 'Internacional', frisian: 'Frísia', frysk: 'Frysk!', antidraughts: 'Antidamas', breakthrough: 'Breakthrough', russian: 'Russa', brazilian: 'Brasileira', fromposition: 'Posição personalizada' };
  const speeds = { ultrabullet: 'UltraBullet', bullet: 'Bullet', blitz: 'Blitz', rapid: 'Rápida', classical: 'Clássica', correspondence: 'Por correspondência' };

  function translateName(name) {
    if (name === 'Anonymous') return 'Anônimo';
    if (name.startsWith('A.I. level')) return 'Computador nível ' + name.slice(11);
    return name;
  }

  function decode(html) {
    return html.replace(/<[^>]+>/g, '').replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&').replace(/&#39;/g, "'").replace(/&quot;/g, '"').trim();
  }

  // ---------- Grade ao vivo (/games/<canal>) ----------

  async function fetchGames(channel) {
    const html = await Net.text(BASE + '/games/' + channel);
    if (html === null) return null;
    const list = [];
    const tileRe = /<a href="[^"]*" class="mini-game[^"]*" data-live="(\w+)" data-state="([^"]+)">([\s\S]*?)<\/a>/g;
    let m;
    while ((m = tileRe.exec(html))) {
      const state = m[2].split('|');
      if (state.length < 3) continue;
      const g = { id: m[1], fen: state[0], size: parseInt(state[1], 10), orientation: state[2], lastMove: state[3] || '', turn: draughtsTurn(state[0]), white: '?', black: '?', clockwhite: -1, clockblack: -1 };
      const userRe = /mini-game__user--(white|black)">([\s\S]*?)<span class="rating">([^<]*)<\/span>/g;
      let u;
      while ((u = userRe.exec(m[3]))) g[u[1]] = translateName(decode(u[2])) + (u[3] ? '  ' + u[3] : '');
      const clockRe = /mini-game__clock--(white|black)" data-time="(\d+)"/g;
      let c;
      while ((c = clockRe.exec(m[3]))) g['clock' + c[1]] = parseInt(c[2], 10);
      list.push(g);
    }
    return list;
  }

  async function finishGame(slot) {
    const d = await Net.json(BASE + '/' + slot.id + '/' + (slot.orientation === 'black' ? 'black' : 'white'), VND);
    if (!d || !d.game) return;
    const s = buildState(d);
    slot.result = isPlaying(s.status) ? 'Fora da lista' : resultText(s.status, s.winner);
    slot.fen = s.fen; slot.lastMove = s.lastMove; slot.turn = s.turn;
    if (s.clockWhite >= 0) slot.clockwhite = s.clockWhite;
    if (s.clockBlack >= 0) slot.clockblack = s.clockBlack;
  }

  function watchGrid(channel, onList, onError) {
    const keeper = new SlotKeeper(finishGame);
    return poller(async () => {
      const list = await fetchGames(channel);
      if (list === null) { onError('Sem resposta do lidraughts — tentando de novo'); return; }
      onList(await keeper.update(list));
    }, 1500);
  }

  // ---------- Partida em foco (JSON da página da partida) ----------

  function playerInfo(p) {
    let name = 'Anônimo', rating = '';
    if (p.user) name = (p.user.title ? p.user.title + ' ' : '') + p.user.username;
    else if (p.ai) name = 'Computador nível ' + p.ai;
    else if (p.name) name = p.name;
    if (p.rating) rating = String(p.rating);
    if (p.user && p.user.profile && p.user.profile.country) rating += '  ·  ' + p.user.profile.country;
    return { name, rating };
  }

  function buildState(d) {
    const game = d.game;
    const s = {
      id: game.id, fen: game.fen, lastMove: game.lastMove || '', turn: game.player, orientation: d.orientation || 'white',
      size: 10, variant: '', speed: game.speed || '', status: game.status ? game.status.name : '', winner: game.winner || '',
      clockRunning: false, clockWhite: -1, clockBlack: -1, clockInitial: 0, clockIncrement: 0,
      white: { name: '?', rating: '' }, black: { name: '?', rating: '' },
    };
    if (game.variant) { s.variant = game.variant.key; if (game.variant.board && game.variant.board.size) s.size = game.variant.board.size[0]; }
    if (d.clock) { s.clockRunning = d.clock.running === true; s.clockWhite = d.clock.white; s.clockBlack = d.clock.black; s.clockInitial = d.clock.initial; s.clockIncrement = d.clock.increment; }
    for (const p of [d.player, d.opponent]) if (p && p.color) s[p.color] = playerInfo(p);
    return s;
  }

  function statusText(s) {
    if (isPlaying(s.status)) return s.turn === 'white' ? 'Ao vivo · vez das brancas' : 'Ao vivo · vez das pretas';
    const reasons = { aborted: 'Partida cancelada', mate: 'Sem lances possíveis', resign: 'Desistência', stalemate: 'Sem lances possíveis', timeout: 'Abandonou a partida', draw: 'Empate', outoftime: 'Tempo esgotado', cheat: 'Trapaça detectada', nostart: 'Partida não começou', variantend: 'Fim da variante' };
    let text = reasons[s.status] || 'Partida encerrada';
    if (s.winner === 'white') text += ' · brancas vencem';
    if (s.winner === 'black') text += ' · pretas vencem';
    return text;
  }

  function description(s) {
    const parts = [];
    if (speeds[s.speed]) parts.push(speeds[s.speed]);
    if (s.clockInitial > 0 || s.clockIncrement > 0) parts.push(Math.floor(s.clockInitial / 60) + '+' + s.clockIncrement);
    if (variants[s.variant]) parts.push(variants[s.variant]);
    return parts.join('  ·  ');
  }

  async function fetchGame(ref) {
    const d = await Net.json(BASE + '/' + ref.id + '/' + (ref.color === 'black' ? 'black' : 'white'), VND);
    if (!d || !d.game) return null;
    const s = buildState(d);
    // Capturas múltiplas: o site manda cada salto com o mesmo número de lance; fica o primeiro
    s.steps = [];
    let lastPly = -1;
    for (const e of d.steps || []) {
      if (e.ply === lastPly) continue;
      s.steps.push({ ply: e.ply, fen: e.fen, uci: e.uci || '', san: e.san || '' });
      lastPly = e.ply;
    }
    s.description = description(s);
    s.statusLabel = statusText(s);
    return s;
  }

  function watchGame(ref, onState, onError) {
    let failed = false, latest = null, socketOn = false;
    const emit = (s, fromSocket) => {
      if (!fromSocket && latest && isPlaying(s.status) && s.steps.length < latest.steps.length) return; // consulta atrasada
      latest = s;
      onState(s);
    };
    // Lance do socket: "W17,18,...:B7,8,..." + ply; saltos da mesma captura repetem o ply
    const applySocketMove = (d) => {
      if (!latest || !isPlaying(latest.status)) return;
      const steps = latest.steps.slice();
      const lastStep = steps[steps.length - 1];
      if (!lastStep || d.ply < lastStep.ply) return;
      let turn = latest.turn;
      if (d.ply === lastStep.ply) {
        if (lastStep.fen.endsWith(d.fen) || lastStep.fen.includes(':' + d.fen)) return; // já temos
        if (!lastStep.live) { p.kick(); return; }
        steps[steps.length - 1] = Object.assign({}, lastStep, { fen: lastStep.fen[0] + ':' + d.fen, uci: lastStep.uci + d.uci.slice(2) });
      } else if (d.ply === lastStep.ply + 1) {
        turn = otherColor(latest.turn);
        steps.push({ ply: d.ply, san: d.san, uci: d.uci, fen: (turn === 'white' ? 'W' : 'B') + ':' + d.fen, live: true });
      } else { p.kick(); return; }
      const last = steps[steps.length - 1];
      const s = Object.assign({}, latest, { steps, fen: last.fen, lastMove: last.uci, turn });
      if (d.clock) { s.clockWhite = d.clock.white; s.clockBlack = d.clock.black; s.clockRunning = true; }
      s.statusLabel = statusText(s);
      emit(s, true);
    };
    const p = poller(async () => {
      const s = await fetchGame(ref);
      failed = !s;
      if (!s) { onError('Sem resposta do lidraughts — tentando de novo'); return; }
      emit(s, false);
      if (!isPlaying(s.status)) stopAll();
    }, () => (failed ? 3000 : socketOn ? 4000 : 150));
    const socket = liveSocket('wss://socket.lidraughts.org/' + ref.id + '/' + (ref.color === 'black' ? 'black' : 'white') + '/socket/v3', applySocketMove, () => p.kick(), (on) => { socketOn = on; });
    const stopAll = () => { p.stop(); socket.stop(); };
    return { stop: stopAll };
  }

  // ---------- Geometria (problemas que saem da solução principal) ----------

  // Aplica saltos ("2312", "1203"...) sem conferir regras; remove as peças puladas e promove
  function applyLegs(fen, legs, n) {
    const squares = n * n / 2;
    const pieces = parseDraughtsFen(fen, squares);
    let captured = 0, last = 0;
    for (const leg of legs) {
      const path = moveSquares(leg);
      for (let k = 0; k + 1 < path.length; k++) {
        const a = path[k], b = path[k + 1];
        const piece = pieces[a];
        pieces[a] = '';
        const ra = draughtsRowCol(a, n, false), rb = draughtsRowCol(b, n, false);
        const dr = Math.sign(rb[0] - ra[0]), dc = Math.sign(rb[1] - ra[1]);
        for (let r = ra[0] + dr, c = ra[1] + dc; r !== rb[0] && r >= 0 && r < n; r += dr, c += dc) {
          const s = draughtsSquareAt(r, c, n);
          if (s && pieces[s]) { pieces[s] = ''; captured++; }
        }
        pieces[b] = piece;
        last = b;
      }
    }
    let turn = 'W';
    if (last) {
      const piece = pieces[last], row = draughtsRowCol(last, n, false)[0];
      if (piece === 'w' && row === 0) pieces[last] = 'wk';
      if (piece === 'b' && row === n - 1) pieces[last] = 'bk';
      if (piece[0] === 'w') turn = 'B';
    }
    const white = [], black = [];
    for (let s = 1; s <= squares; s++) {
      const p = pieces[s];
      if (!p) continue;
      (p[0] === 'w' ? white : black).push((p.length === 2 ? 'K' : '') + s);
    }
    return { fen: turn + ':W' + white.join(',') + ':B' + black.join(','), capture: captured > 0 };
  }

  return { BASE, VND, watchGrid, watchGame, applyLegs };
})();

// ---------- Problemas do lidraughts (/training) ----------
// Igual ao ui/puzzle do site: puzzle.color é quem resolve; lines começa pelo lance
// do jogador, salto a salto, até "win" (resolvido) ou "retry" (bom, mas há melhor).

class DraughtsPuzzleView {
  constructor() {
    this.root = el('div', { class: 'puzzle' });
    this.board = new Board('draughts', 880);
    Object.assign(this.board.root.style, { position: 'absolute', left: '60px', top: '150px' });
    const panel = (top, cls) => { const d = el('div', { class: 'panel ' + cls }); d.style.top = top + 'px'; return d; };
    this.titleEl = panel(150, 'big');
    this.infoEl = panel(228, 'sub');
    this.sideEl = panel(300, 'side hidden');
    this.messageEl = panel(420, 'message-big');
    this.detailEl = panel(560, 'detail');
    this.buttonsEl = panel(740, '');
    this.hintEl = panel(960, 'hint');
    this.buttons = ['Ver solução', 'Próximo problema'].map((t) => { const b = el('div', { class: 'button', text: t }); this.buttonsEl.appendChild(b); return b; });
    this.root.append(el('div', { class: 'frame', style: { left: '52px', top: '142px', width: '896px', height: '896px' } }), this.board.root, this.titleEl, this.infoEl, this.sideEl, this.messageEl, this.detailEl, this.buttonsEl, this.hintEl);
    this.n = 10; this.cursor = [6, 5]; this.selected = 0; this.phase = 'idle'; this.loaded = false;
    this.area = 'board'; this.buttonIndex = 0; this.focused = true; this.timer = null; this.tag = 0;
  }

  activate() { if (!this.loaded) this.load(); }
  deactivate() {}
  setFocused(f) { this.focused = f; this.renderFocus(); }

  async load() {
    this.loaded = true;
    clearTimeout(this.timer);
    this.phase = 'loading'; this.selected = 0;
    this.sideEl.classList.add('hidden');
    this.titleEl.textContent = 'Problemas'; this.infoEl.textContent = '';
    this.setMessage('Carregando um problema…', '#9a958c', '');
    this.renderFocus();
    const tag = ++this.tag;
    const html = await Net.text(Lidraughts.BASE + '/training');
    if (tag !== this.tag) return;
    let data = null;
    if (html) {
      const i = html.indexOf('lidraughts.puzzle = ');
      if (i >= 0) {
        let body = html.slice(i + 20);
        body = body.slice(0, body.indexOf('</script>')).trim().replace(/;$/, '');
        try { data = JSON.parse(body); } catch (e) { data = null; }
      }
    }
    if (!data || !data.data || !data.data.puzzle) {
      this.phase = 'error';
      this.setMessage('Não consegui carregar o problema.', '#e07a5f', 'OK: tentar de novo');
      return;
    }
    const d = data.data, p = d.puzzle;
    this.puzzle = p;
    this.n = p.variant && p.variant.board ? p.variant.board.size[0] : 10;
    this.userColor = p.color;
    this.flipped = this.userColor === 'black';
    this.solution = this.groupBranch(p.branch);
    this.lines = p.lines;
    this.moveIndex = 0; this.onBranch = true; this.failed = false; this.selected = 0;
    this.fen = p.fen; this.lastMove = ''; this.history = d.history;
    this.titleEl.textContent = 'Problema #' + p.id;
    this.infoEl.textContent = 'Nível ' + p.rating + '  ·  tentado ' + p.attempts + ' vezes';
    const piece = this.userColor === 'black' ? 'b' : 'w';
    this.sideEl.textContent = '';
    this.sideEl.append(el('img', { src: 'img/piece_' + piece + '.png' }), document.createTextNode(this.userColor === 'black' ? 'Você joga com as pretas' : 'Você joga com as brancas'));
    this.sideEl.classList.remove('hidden');
    this.cursor = [this.n - 3, Math.floor(this.n / 2)];
    this.draw(false);
    this.phase = 'intro';
    this.setMessage('', '#9a958c', '');
    this.schedule(() => {
      const h = this.history;
      if (h && h.fen) { this.fen = h.fen; this.lastMove = h.uci || ''; this.draw(true); Sound.play((h.san || '').includes('x') ? 'capture' : 'move'); }
      this.yourTurn();
    }, 500);
    this.renderFocus();
  }

  groupBranch(node) {
    const moves = [];
    while (node && node.uci) {
      const capture = (node.san || '').includes('x');
      const current = moves[moves.length - 1];
      if (current && node.uci.slice(0, 2) === current.legs[current.legs.length - 1].slice(-2)) {
        current.legs.push(node.uci); current.fen = node.fen; current.capture = current.capture || capture;
      } else moves.push({ legs: [node.uci], fen: node.fen, capture });
      node = node.children && node.children[0];
    }
    return moves;
  }

  // Lances inteiros a partir de um nó de lines: [{ legs, from, to, next }]
  collectMoves(node) {
    const result = [];
    if (!node || typeof node !== 'object') return result;
    const extend = (legs, next) => {
      const lastTo = legs[legs.length - 1].slice(-2);
      let continued = false;
      if (next && typeof next === 'object') {
        for (const key of Object.keys(next)) if (key.slice(0, 2) === lastTo) { extend(legs.concat([key]), next[key]); continued = true; }
      }
      if (!continued) result.push({ legs, from: parseInt(legs[0].slice(0, 2), 10), to: parseInt(lastTo, 10), next });
    };
    for (const key of Object.keys(node)) extend([key], node[key]);
    return result;
  }

  isDone(node) { return !node || typeof node !== 'object'; }

  replyWins(node) {
    if (this.isDone(node)) return true;
    for (const key of Object.keys(node)) { if (!this.isDone(node[key])) return false; if (node[key] === 'win') return true; }
    return false;
  }

  playMove(move) {
    let capture = false, used = false;
    if (this.onBranch && this.moveIndex < this.solution.length) {
      const sol = this.solution[this.moveIndex];
      if (sol.legs.join(',') === move.legs.join(',')) { this.fen = sol.fen; capture = sol.capture; used = true; }
    }
    if (!used) { this.onBranch = false; const r = Lidraughts.applyLegs(this.fen, move.legs, this.n); this.fen = r.fen; capture = r.capture; }
    this.lastMove = move.legs[0].slice(0, 2) + move.legs.map((l) => l.slice(-2)).join('');
    this.moveIndex++;
    this.lines = move.next;
    this.selected = 0;
    this.draw(true);
    Sound.play(capture ? 'capture' : 'move');
  }

  nextLineMove() {
    const candidates = this.collectMoves(this.lines);
    if (!candidates.length) return null;
    if (this.onBranch && this.moveIndex < this.solution.length) {
      const wanted = this.solution[this.moveIndex].legs.join(',');
      const c = candidates.find((x) => x.legs.join(',') === wanted);
      if (c) return c;
    }
    return candidates[0];
  }

  yourTurn() {
    this.phase = 'play';
    this.setMessage('Sua vez: encontre o melhor lance das ' + (this.userColor === 'black' ? 'pretas' : 'brancas'), '#f0c674', '');
    this.renderFocus();
  }

  tryMove(from, dest) {
    const found = this.collectMoves(this.lines).find((c) => c.from === from && c.to === dest);
    if (!found) {
      this.failed = true; this.selected = 0;
      this.setMessage('Não é esse lance. Tente de novo.', '#e07a5f', 'Se quiser, vá em "Ver solução" à direita.');
      return;
    }
    if (this.isDone(found.next) && found.next !== 'win') {
      this.selected = 0;
      this.setMessage('Bom lance, mas há um melhor. Tente de novo.', '#f0c674', '');
      return;
    }
    this.playMove(found);
    if (this.replyWins(this.lines)) this.finish();
    else {
      this.phase = 'busy';
      this.setMessage('Isso! Continue…', '#8fbf5a', '');
      this.schedule(() => this.opponent(), 700);
    }
  }

  opponent() {
    const move = this.nextLineMove();
    if (!move) return;
    this.playMove(move);
    if (this.isDone(this.lines)) this.finish(); else this.yourTurn();
  }

  finish() {
    if (this.phase === 'solution') this.setMessage('Essa é a solução.', '#f0c674', 'OK: próximo problema');
    else if (this.failed) this.setMessage('Resolvido, mas com erro no caminho.', '#8fbf5a', 'OK: próximo problema');
    else this.setMessage('Muito bem! Problema resolvido.', '#8fbf5a', 'OK: próximo problema');
    this.phase = 'done'; this.buttonIndex = 1;
    this.renderFocus();
  }

  showSolution() {
    if (this.phase !== 'play' && this.phase !== 'busy') return;
    this.failed = true; this.selected = 0; this.phase = 'solution';
    this.setMessage('Mostrando a solução…', '#9a958c', '');
    const step = () => {
      const move = this.nextLineMove();
      if (!move) { this.finish(); return; }
      this.playMove(move);
      if (this.isDone(this.lines)) this.finish(); else this.schedule(step, 1000);
    };
    this.schedule(step, 300);
  }

  schedule(fn, ms) { clearTimeout(this.timer); this.timer = setTimeout(() => { fn(); this.renderFocus(); }, ms); }
  setMessage(text, color, detail) { this.messageEl.textContent = text; this.messageEl.style.color = color; this.detailEl.textContent = detail; }

  draw(animate) {
    this.board.draw({ fen: this.fen, size: this.n, flipped: this.flipped, lastMove: this.lastMove, id: 'puzzle' + (this.puzzle ? this.puzzle.id : ''), animate });
    this.renderFocus();
  }

  renderFocus() {
    this.board.clearOverlay();
    if (this.selected) this.board.overlayCell(draughtsRowCol(this.selected, this.n, this.flipped), 'selection');
    if (this.focused && this.area === 'board' && this.phase !== 'loading') this.board.overlayCell(this.cursor, 'cursor');
    this.buttons.forEach((b, i) => b.classList.toggle('focus', this.focused && this.area === 'buttons' && i === this.buttonIndex));
    this.hintEl.textContent = this.area === 'buttons' ? 'OK: escolher  ·  Esquerda: tabuleiro  ·  Cima: seções' : 'Setas: mover  ·  OK: peça e depois a casa  ·  Direita (na borda): botões';
  }

  handleKey(key) {
    if (key === 'fastforward') { this.load(); return true; }
    if (key === 'play') { this.showSolution(); return true; }
    if (this.area === 'buttons') {
      if (key === 'up') { if (this.buttonIndex === 0) return false; this.buttonIndex--; }
      else if (key === 'down') { if (this.buttonIndex < this.buttons.length - 1) this.buttonIndex++; }
      else if (key === 'left') this.area = 'board';
      else if (key === 'OK') { if (this.buttonIndex === 0) this.showSolution(); else this.load(); }
      else return false;
      this.renderFocus();
      return true;
    }
    const [r, c] = this.cursor;
    if (key === 'up') { if (r === 0) return false; this.cursor = [r - 1, c]; }
    else if (key === 'down') { if (r < this.n - 1) this.cursor = [r + 1, c]; }
    else if (key === 'left') { if (c > 0) this.cursor = [r, c - 1]; }
    else if (key === 'right') { if (c < this.n - 1) this.cursor = [r, c + 1]; else this.area = 'buttons'; }
    else if (key === 'OK') this.pressOk();
    else return false;
    this.renderFocus();
    return true;
  }

  pressOk() {
    if (this.phase === 'done' || this.phase === 'error') { this.load(); return; }
    if (this.phase !== 'play') return;
    let [row, col] = this.cursor;
    if (this.flipped) { row = this.n - 1 - row; col = this.n - 1 - col; }
    const s = draughtsSquareAt(row, col, this.n);
    if (!s) return;
    const pieces = parseDraughtsFen(this.fen, this.n * this.n / 2);
    const mine = (pieces[s] || '')[0] === this.userColor[0];
    if (s === this.selected) this.selected = 0;
    else if (mine) this.selected = s;
    else if (this.selected) this.tryMove(this.selected, s);
  }
}

// ---------- Estudos do lidraughts (/study) ----------

class DraughtsStudyView {
  constructor() {
    this.root = el('div', { class: 'study' });
    this.list = el('div');
    this.rowsEl = el('div');
    this.listMessage = el('div', { class: 'message' });
    this.listHint = el('div', { class: 'abs hint', style: { left: '1010px', top: '34px', width: '500px', textAlign: 'right', fontSize: '28px' } });
    this.list.append(this.rowsEl, this.listMessage, this.listHint);
    this.rows = [];
    for (let i = 0; i < 8; i++) {
      const row = el('div', { class: 'row hidden' }, [el('div', { class: 't1' }), el('div', { class: 't2' })]);
      row.style.top = (150 + i * 108) + 'px';
      this.rowsEl.appendChild(row);
      this.rows.push(row);
    }
    this.viewer = el('div', { class: 'hidden' });
    this.board = new Board('draughts', 880);
    Object.assign(this.board.root.style, { position: 'absolute', left: '60px', top: '150px' });
    const panel = (top, cls, extra = {}) => { const d = el('div', { class: 'panel ' + cls }); d.style.top = top + 'px'; Object.assign(d.style, extra); return d; };
    this.nameEl = panel(140, 'big', { fontSize: '40px', maxHeight: '110px', overflow: 'hidden' });
    this.chapterEl = panel(250, 'sub');
    this.moveEl = panel(340, 'moveinfo history', { fontSize: '34px' });
    this.commentEl = panel(400, 'comment', { height: '540px' });
    this.viewerHint = panel(960, 'hint'); this.viewerHint.textContent = 'Esquerda / direita: lances  ·  Cima / baixo: capítulos  ·  Voltar: lista';
    this.viewer.append(el('div', { class: 'frame', style: { left: '52px', top: '142px', width: '896px', height: '896px' } }), this.board.root, this.nameEl, this.chapterEl, this.moveEl, this.commentEl, this.viewerHint);
    this.root.append(this.list, this.viewer);
    this.studies = []; this.page = 0; this.hasMore = true; this.loading = false;
    this.focusIndex = 0; this.firstRow = 0; this.mode = 'list'; this.focused = true; this.nodes = []; this.nodeIndex = 0;
  }

  activate() { if (this.page === 0 && !this.loading) this.loadPage(); }
  deactivate() {}
  setFocused(f) { this.focused = f; this.renderRows(); }

  async loadPage() {
    this.loading = true;
    if (!this.studies.length) this.listMessage.textContent = 'Carregando os estudos…';
    const d = await Net.json(Lidraughts.BASE + '/study/all/popular?page=' + (this.page + 1), Lidraughts.VND);
    this.loading = false;
    if (!d || !d.paginator) { if (!this.studies.length) this.listMessage.textContent = 'Não consegui carregar os estudos. OK: tentar de novo'; return; }
    this.page++;
    for (const s of d.paginator.currentPageResults) {
      this.studies.push({ id: s.id, name: stripSymbols(s.name), owner: s.owner ? s.owner.name : '', likes: s.likes, chapters: (s.chapters || []).map(stripSymbols) });
    }
    this.hasMore = !!d.paginator.nextPage && d.paginator.currentPageResults.length > 0;
    this.listMessage.textContent = '';
    this.renderRows();
  }

  renderRows() {
    this.rows.forEach((row, i) => {
      const s = this.studies[this.firstRow + i];
      row.classList.toggle('hidden', !s);
      if (!s) return;
      row.children[0].textContent = s.name;
      row.children[1].textContent = s.owner + '  ·  ' + s.likes + ' curtidas' + (s.chapters.length ? '  ·  ' + s.chapters.join(', ') : '');
      row.classList.toggle('focus', this.focused && this.firstRow + i === this.focusIndex);
    });
    this.listHint.textContent = this.focused && this.mode === 'list' ? 'OK: abrir  ·  Cima: seções' : '';
  }

  openStudy(s) {
    this.mode = 'viewer';
    this.study = { id: s.id, name: s.name, chapters: [] };
    this.chapterIndex = 0; this.nodes = [];
    this.list.classList.add('hidden'); this.viewer.classList.remove('hidden');
    this.nameEl.textContent = s.name; this.chapterEl.textContent = ''; this.moveEl.textContent = '';
    this.commentEl.textContent = 'Carregando o estudo…';
    this.board.clearOverlay();
    this.loadChapter('', true);
  }

  closeStudy() { this.mode = 'list'; this.viewer.classList.add('hidden'); this.list.classList.remove('hidden'); this.study = null; this.renderRows(); }

  async loadChapter(chapterId, first) {
    const study = this.study;
    const d = await Net.json(Lidraughts.BASE + '/study/' + study.id + (chapterId ? '/' + chapterId : ''), Lidraughts.VND);
    if (this.study !== study) return;
    if (!d || !d.study || !d.analysis) { this.commentEl.textContent = 'Não consegui carregar o capítulo. Voltar: lista'; return; }
    study.chapters = d.study.chapters || study.chapters;
    const current = d.study.chapter ? d.study.chapter.id : '';
    // Começa sempre pelo primeiro capítulo
    if (first && study.chapters.length && current !== study.chapters[0].id) { this.loadChapter(study.chapters[0].id, false); return; }
    this.chapterIndex = Math.max(0, study.chapters.findIndex((c) => c.id === current));
    this.chapterId = current;
    const a = d.analysis;
    this.n = a.game && a.game.variant && a.game.variant.board ? a.game.variant.board.size[0] : 10;
    this.flipped = a.orientation === 'black';
    this.nodes = a.treeParts || [];
    this.nodeIndex = 0;
    this.showChapterTitle();
    this.showNode(false);
  }

  showChapterTitle() {
    const ch = this.study.chapters;
    this.chapterEl.textContent = 'Capítulo ' + (this.chapterIndex + 1) + ' de ' + ch.length + (ch[this.chapterIndex] ? '  ·  ' + stripSymbols(ch[this.chapterIndex].name) : '');
  }

  showNode(animate) {
    if (!this.nodes.length) return;
    const node = this.nodes[this.nodeIndex];
    this.board.draw({ fen: node.fen, size: this.n, flipped: this.flipped, lastMove: node.uci || '', id: 'study' + this.chapterId, animate });
    const total = this.nodes.length - 1;
    if (this.nodeIndex === 0) this.moveEl.textContent = 'Posição inicial' + (total ? '  ·  ' + total + ' lances' : '');
    else {
      const number = Math.floor((node.ply + 1) / 2);
      this.moveEl.textContent = number + (draughtsTurn(node.fen) === 'white' ? '... ' : '. ') + node.san + '  ·  lance ' + this.nodeIndex + ' de ' + total;
    }
    this.commentEl.textContent = (node.comments || []).map((c) => stripSymbols(c.text || '')).join('\n\n');
    this.board.clearOverlay();
    this.board.drawShapes(node.shapes || [], this.flipped);
  }

  handleKey(key) {
    if (this.mode === 'viewer') return this.viewerKey(key);
    const count = this.studies.length;
    if (key === 'OK' && count === 0) { if (!this.loading) this.loadPage(); return true; }
    if (key === 'up') { if (this.focusIndex === 0) return false; this.focusIndex--; }
    else if (key === 'down') { if (this.focusIndex < count - 1) this.focusIndex++; }
    else if (key === 'OK') { this.openStudy(this.studies[this.focusIndex]); return true; }
    else if (key === 'back') return false;
    else return key === 'left' || key === 'right';
    if (this.focusIndex < this.firstRow) this.firstRow = this.focusIndex;
    if (this.focusIndex >= this.firstRow + 8) this.firstRow = this.focusIndex - 7;
    if (this.hasMore && !this.loading && this.focusIndex >= count - 3) this.loadPage();
    this.renderRows();
    return true;
  }

  viewerKey(key) {
    if (key === 'back') { this.closeStudy(); return true; }
    const last = this.nodes.length - 1;
    if (key === 'right' || key === 'OK') {
      if (this.nodeIndex < last) { this.nodeIndex++; this.showNode(true); Sound.play((this.nodes[this.nodeIndex].san || '').includes('x') ? 'capture' : 'move'); }
    } else if (key === 'left') {
      if (this.nodeIndex > 0) { this.nodeIndex--; this.showNode(false); if (this.nodeIndex > 0) Sound.play((this.nodes[this.nodeIndex].san || '').includes('x') ? 'capture' : 'move'); }
    } else if (key === 'up' || key === 'down') {
      const i = this.chapterIndex + (key === 'up' ? -1 : 1);
      if (this.study && i >= 0 && i < this.study.chapters.length) {
        this.chapterIndex = i; this.nodes = []; this.moveEl.textContent = '';
        this.commentEl.textContent = 'Carregando o capítulo…';
        this.board.clearOverlay();
        this.showChapterTitle();
        this.loadChapter(this.study.chapters[i].id, false);
      }
    } else return false;
    return true;
  }
}
