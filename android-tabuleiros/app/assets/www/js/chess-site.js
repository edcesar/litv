// Lichess (xadrez): ao vivo, problemas, streak, temas e estudos. Só a API oficial
// (/api/...) funciona fora do navegador; as páginas normais ficam atrás de uma
// proteção anti-robô.
'use strict';

const Lichess = (() => {
  const BASE = 'https://lichess.org';

  function playerName(players, color) {
    const p = players && players[color];
    if (!p) return { name: '?', rating: '' };
    let name = 'Anônimo';
    if (p.user) name = (p.user.title ? p.user.title + ' ' : '') + p.user.name;
    else if (p.aiLevel) name = 'Stockfish nível ' + p.aiLevel;
    else if (p.name) name = p.name;
    return { name, rating: p.rating ? String(p.rating) : '' };
  }
  const tileName = (players, color) => { const p = playerName(players, color); return p.name + (p.rating ? '  ' + p.rating : ''); };

  // Relógios (centésimos, um por lance) -> segundos de cada lado agora
  function clocksOf(d, turn) {
    const out = { white: -1, black: -1 };
    const c = d.clocks;
    if (c && c.length >= 2) {
      const last = c.length - 1;
      out[last % 2 === 0 ? 'white' : 'black'] = c[last] / 100;
      out[last % 2 === 0 ? 'black' : 'white'] = c[last - 1] / 100;
      if (d.status === 'started' && d.lastMoveAt) {
        const elapsed = (Date.now() - d.lastMoveAt) / 1000;
        if (elapsed > 0) out[turn] -= elapsed;
      }
    } else if (d.clock) out.white = out.black = d.clock.initial;
    return out;
  }

  // ---------- Grade ao vivo (canais da Lichess TV) ----------

  function liveGame(d) {
    const turn = Chess.turnOf(d.lastFen);
    const clocks = clocksOf(d, turn);
    return { id: d.id, fen: d.lastFen, size: 8, orientation: 'white', lastMove: d.lastMove || '', turn, white: tileName(d.players, 'white'), black: tileName(d.players, 'black'), clockwhite: clocks.white, clockblack: clocks.black };
  }

  async function finishGame(slot) {
    const d = await Net.json(BASE + '/game/export/' + slot.id + '?moves=false&lastFen=true&clocks=false&opening=false');
    if (!d) return;
    slot.result = isPlaying(d.status) ? 'Fora da lista' : resultText(d.status || '', d.winner || '');
    if (d.lastFen) slot.fen = d.lastFen;
    if (d.lastMove) slot.lastMove = d.lastMove;
  }

  function watchGrid(channel, onList, onError) {
    const keeper = new SlotKeeper(finishGame);
    return poller(async () => {
      const list = await Net.ndjson(BASE + '/api/tv/' + channel + '?nb=15&moves=false&lastFen=true&clocks=true&opening=false');
      if (list === null) { onError('Sem resposta do lichess — tentando de novo'); return; }
      onList(await keeper.update(list.filter((d) => d.id && d.lastFen).map(liveGame)));
    }, 2000);
  }

  // ---------- Partida em foco ----------
  // A lista do canal (~1 s atrás do site, com todos os lances) é a fonte mais rápida;
  // a exportação fica em cache ~10 s e só entra quando a partida sai da lista.

  const speeds = { ultraBullet: 'UltraBullet', bullet: 'Bullet', blitz: 'Blitz', rapid: 'Rápida', classical: 'Clássica', correspondence: 'Por correspondência' };
  const variantNames = { chess960: 'Chess960', fromPosition: 'Posição personalizada', crazyhouse: 'Crazyhouse', antichess: 'Antichess', atomic: 'Atômico', horde: 'Horda', kingOfTheHill: 'Rei da colina', racingKings: 'Corrida de reis', threeCheck: 'Três xeques' };

  function describe(d) {
    const parts = [];
    if (speeds[d.speed]) parts.push(speeds[d.speed]);
    if (d.clock) parts.push(Math.floor(d.clock.initial / 60) + '+' + d.clock.increment);
    if (variantNames[d.variant]) parts.push(variantNames[d.variant]);
    parts.push(d.rated ? 'Valendo rating' : 'Amistosa');
    return parts.join('  ·  ');
  }

  function statusLabel(s) {
    if (isPlaying(s.status)) return 'Ao vivo · vez das ' + (s.turn === 'black' ? 'pretas' : 'brancas') + (s.check ? ' · xeque!' : '');
    const reasons = { mate: 'Xeque-mate', resign: 'Desistência', stalemate: 'Afogamento', timeout: 'Abandonou a partida', draw: 'Empate', outoftime: 'Tempo esgotado', cheat: 'Trapaça detectada', noStart: 'Partida não começou', aborted: 'Partida cancelada', variantEnd: 'Fim da variante' };
    let text = reasons[s.status] || 'Partida encerrada';
    if (s.winner === 'white') text += ' · brancas vencem';
    if (s.winner === 'black') text += ' · pretas vencem';
    return text;
  }

  function watchGame(ref, onState, onError) {
    let misses = 0, failed = false;
    const cache = { sans: 0, steps: null, ps: null };

    const fetchData = async () => {
      if (ref.channel && misses < 2) {
        const text = await Net.text(BASE + '/api/tv/' + ref.channel + '?nb=30&moves=true&lastFen=true&clocks=true&opening=true', 'application/x-ndjson');
        if (text !== null) {
          const key = '"id":"' + ref.id + '"';
          const line = text.split('\n').find((l) => l.includes(key));
          if (line) { misses = 0; try { return JSON.parse(line); } catch (e) { /* segue */ } }
          misses++;
        }
      }
      return Net.json(BASE + '/game/export/' + ref.id + '?moves=true&clocks=true&lastFen=true&opening=true');
    };

    const build = (d) => {
      const status = d.status === 'created' ? 'started' : d.status || 'started';
      const s = { id: d.id, size: 8, orientation: ref.color === 'black' ? 'black' : 'white', status, winner: d.winner || '', lastMove: d.lastMove || '', white: playerName(d.players, 'white'), black: playerName(d.players, 'black'), check: '' };
      // Histórico: só os lances novos são aplicados a cada consulta
      const sans = d.moves ? d.moves.split(' ') : [];
      const start = d.initialFen || Chess.START;
      if (!cache.steps || sans.length < cache.sans || cache.sans > cache.steps.length - 1) {
        cache.ps = Chess.parse(start);
        cache.steps = [{ ply: 0, san: '', uci: '', fen: Chess.toFen(cache.ps) }];
        cache.sans = 0;
      }
      for (let i = cache.sans; i < sans.length; i++) {
        const mv = Chess.sanMove(cache.ps, sans[i]);
        if (!mv) break;
        cache.ps = Chess.apply(cache.ps, mv);
        cache.steps.push({ ply: i + 1, san: sans[i], uci: Chess.moveUci(mv), fen: Chess.toFen(cache.ps), capture: cache.ps.captured });
        cache.sans = i + 1;
      }
      const steps = cache.steps.slice();
      let live = cache.ps;
      const board = (f) => f.split(' ')[0];
      if (d.lastFen && board(d.lastFen) !== board(Chess.toFen(live)) && s.lastMove) {
        const mv = Chess.uciMove(live, s.lastMove);
        if (mv) {
          const next = Chess.apply(live, mv);
          if (board(Chess.toFen(next)) === board(d.lastFen)) {
            steps.push({ ply: steps.length, san: Chess.moveSan(live, mv), uci: s.lastMove, fen: Chess.toFen(next), capture: next.captured });
            live = next;
          }
        }
      }
      if (d.lastFen && board(d.lastFen) !== board(steps[steps.length - 1].fen)) {
        steps.push({ ply: steps[steps.length - 1].ply + 1, san: '', uci: s.lastMove, fen: d.lastFen, pending: true });
      }
      s.steps = steps;
      s.fen = d.lastFen || steps[steps.length - 1].fen;
      s.turn = Chess.turnOf(s.fen);
      if (board(Chess.toFen(live)) === board(s.fen)) s.check = Chess.checkSquare(live);
      const clocks = clocksOf(d, s.turn);
      s.clockWhite = clocks.white; s.clockBlack = clocks.black;
      s.clockRunning = status === 'started' && !!(d.clocks && d.clocks.length >= 2);
      s.description = describe(d);
      s.statusLabel = statusLabel(s);
      return s;
    };

    // Lance do socket aplicado sobre o último estado (sem esperar a consulta)
    let latest = null, socketOn = false;
    const emit = (s, fromSocket) => {
      if (!fromSocket && latest && isPlaying(s.status) && s.steps.length < latest.steps.length) return; // consulta atrasada
      latest = s;
      onState(s);
    };
    const applySocketMove = (d) => {
      if (!latest || !isPlaying(latest.status)) return;
      const lastStep = latest.steps[latest.steps.length - 1];
      if (d.ply <= lastStep.ply && !lastStep.pending) return; // já temos
      const base = lastStep.pending ? latest.steps[latest.steps.length - 2] : lastStep;
      if (!base || d.ply !== base.ply + 1) { p.kick(); return; } // faltou lance: consulta
      const ps = Chess.parse(base.fen);
      const mv = Chess.uciMove(ps, d.uci);
      if (!mv) { p.kick(); return; }
      const next = Chess.apply(ps, mv);
      const fen = Chess.toFen(next);
      if (fen.split(' ')[0] !== d.fen) { p.kick(); return; }
      const steps = latest.steps.filter((st) => !st.pending).concat([{ ply: d.ply, san: d.san, uci: d.uci, fen, capture: next.captured }]);
      const s = Object.assign({}, latest, { steps, fen, lastMove: d.uci, turn: Chess.turnOf(fen), check: Chess.checkSquare(next) });
      if (d.clock) { s.clockWhite = d.clock.white; s.clockBlack = d.clock.black; s.clockRunning = true; }
      s.statusLabel = statusLabel(s);
      cache.ps = next; cache.steps = steps; cache.sans = Math.max(cache.sans, d.ply);
      emit(s, true);
    };

    const p = poller(async () => {
      const d = await fetchData();
      failed = !d || !d.id;
      if (failed) { onError('Sem resposta do lichess — tentando de novo'); return; }
      const s = build(d);
      emit(s, false);
      if (!isPlaying(s.status)) stopAll();
    }, () => (failed ? 3000 : socketOn ? 4000 : 150));
    const socket = liveSocket('wss://socket.lichess.org/watch/' + ref.id + '/' + (ref.color === 'black' ? 'black' : 'white') + '/v6', applySocketMove, () => p.kick(), (on) => { socketOn = on; });
    const stopAll = () => { p.stop(); socket.stop(); };
    return { stop: stopAll };
  }

  return { BASE, watchGrid, watchGame, tileName, playerName };
})();

// ---------- Problemas do lichess (training, streak, temas) ----------
// Como em lichess.org/training: a posição aparece, o último lance do adversário é
// animado, o jogador acha os lances da solução (UCI) e o adversário responde
// sozinho; outro xeque-mate também vale; lance errado aparece e volta.

class ChessPuzzleView {
  // mode: "training", "streak" ou "theme"
  constructor(mode) {
    this.mode = mode;
    this.root = el('div', { class: 'puzzle' });
    this.board = new Board('chess', 880);
    Object.assign(this.board.root.style, { position: 'absolute', left: '60px', top: '150px' });
    const panel = (top, cls) => { const d = el('div', { class: 'panel ' + cls }); d.style.top = top + 'px'; return d; };
    this.titleEl = panel(150, 'big');
    this.infoEl = panel(228, 'sub');
    this.sideEl = panel(300, 'side hidden');
    this.messageEl = panel(420, 'message-big');
    this.detailEl = panel(560, 'detail');
    this.buttonsEl = panel(740, '');
    this.hintEl = panel(960, 'hint');
    const labels = mode === 'streak' ? ['Pular este (1 vez)', 'Novo streak'] : ['Ver solução', 'Próximo problema'];
    this.buttons = labels.map((t) => { const b = el('div', { class: 'button', text: t }); this.buttonsEl.appendChild(b); return b; });
    this.root.append(el('div', { class: 'frame', style: { left: '52px', top: '142px', width: '896px', height: '896px' } }), this.board.root, this.titleEl, this.infoEl, this.sideEl, this.messageEl, this.detailEl, this.buttonsEl, this.hintEl);
    this.cursor = [6, 4]; this.selected = -1; this.targets = []; this.phase = 'idle'; this.loaded = false;
    this.area = 'board'; this.buttonIndex = 0; this.focused = true; this.timer = null; this.tag = 0; this.puzzleId = '';
    this.streakIds = []; this.streakPos = 0; this.score = 0; this.skipUsed = false;
    this.angle = ''; this.angleName = '';
  }

  activate() { if (!this.loaded) this.restart(); }
  deactivate() { clearTimeout(this.timer); }
  setFocused(f) { this.focused = f; this.renderFocus(); }

  restart() { this.streakIds = []; this.streakPos = 0; this.score = 0; this.skipUsed = false; this.load(); }

  setTitle() {
    if (this.mode === 'streak') this.titleEl.textContent = 'Streak: ' + this.score;
    else if (this.mode === 'theme') this.titleEl.textContent = this.angleName;
    else this.titleEl.textContent = this.puzzleId ? 'Problema #' + this.puzzleId : 'Problemas';
  }

  async load() {
    this.loaded = true;
    clearTimeout(this.timer);
    this.phase = 'loading'; this.selected = -1; this.targets = []; this.puzzleId = '';
    this.sideEl.classList.add('hidden');
    this.setTitle(); this.infoEl.textContent = '';
    this.setMessage('Carregando um problema…', '#9a958c', '');
    this.renderFocus();
    let url = Lichess.BASE + '/api/puzzle/next';
    if (this.mode === 'theme' && this.angle) url += '?angle=' + this.angle;
    else if (this.mode === 'streak') {
      if (!this.streakIds.length) url = Lichess.BASE + '/api/streak';
      else if (this.streakPos < this.streakIds.length) url = Lichess.BASE + '/api/puzzle/' + this.streakIds[this.streakPos];
    }
    const tag = ++this.tag;
    const d = await Net.json(url);
    if (tag !== this.tag) return;
    if (!d || !d.puzzle || !d.game) {
      this.phase = 'error';
      this.setMessage('Não consegui carregar o problema.', '#e07a5f', 'OK: tentar de novo');
      this.renderFocus();
      return;
    }
    const p = d.puzzle;
    if (d.streak) { this.streakIds = d.streak.split(' '); this.streakPos = 0; }
    // Partida de origem até o último lance do adversário: posição antes e depois dele
    const steps = Chess.replay(Chess.START, (d.game.pgn || '').split(' '));
    const last = steps[steps.length - 1];
    let fen = last.fen, prevFen = steps.length > 1 ? steps[steps.length - 2].fen : fen, lastMove = last.uci, capture = !!last.capture;
    if (p.fen && p.fen.split(' ')[0] !== fen.split(' ')[0]) { fen = p.fen; prevFen = p.fen; lastMove = p.lastMove || ''; }
    this.puzzleId = p.id; this.solution = p.solution; this.solIndex = 0; this.failed = false;
    this.userColor = Chess.turnOf(fen);
    this.flipped = this.userColor === 'black';
    this.setTitle();
    this.infoEl.textContent = 'Nível ' + p.rating + (p.plays ? '  ·  jogado ' + p.plays + ' vezes' : '');
    this.sideEl.textContent = '';
    this.sideEl.append(el('img', { src: 'img/chess/' + (this.userColor === 'black' ? 'bk' : 'wk') + '.png' }), document.createTextNode(this.userColor === 'black' ? 'Você joga com as pretas' : 'Você joga com as brancas'));
    this.sideEl.classList.remove('hidden');
    this.cursor = [6, 4];
    this.ps = Chess.parse(prevFen); this.lastMove = '';
    this.draw(false);
    this.phase = 'intro';
    this.setMessage('', '#9a958c', '');
    this.schedule(() => {
      this.ps = Chess.parse(fen); this.lastMove = lastMove;
      this.draw(true);
      Sound.play(capture ? 'chess_capture' : 'chess_move');
      this.yourTurn();
    }, 500);
  }

  yourTurn() {
    this.phase = 'play';
    this.setMessage('Sua vez: encontre o melhor lance das ' + (this.userColor === 'black' ? 'pretas' : 'brancas'), '#f0c674', this.failed ? 'Esse problema já conta como errado.' : '');
  }

  playUci(uci) {
    const mv = Chess.uciMove(this.ps, uci);
    if (!mv) return;
    this.ps = Chess.apply(this.ps, mv); this.lastMove = Chess.moveUci(mv);
    this.draw(true);
    Sound.play(this.ps.captured ? 'chess_capture' : 'chess_move');
  }

  userMove(mv) {
    this.selected = -1; this.targets = [];
    const expected = Chess.uciMove(this.ps, this.solution[this.solIndex]);
    const correct = expected && expected.from === mv.from && expected.to === mv.to && expected.promo === mv.promo;
    const before = this.ps, beforeMove = this.lastMove;
    this.ps = Chess.apply(this.ps, mv); this.lastMove = Chess.moveUci(mv);
    this.draw(true);
    Sound.play(this.ps.captured ? 'chess_capture' : 'chess_move');
    if (correct) {
      this.solIndex++;
      if (this.solIndex >= this.solution.length) this.solved();
      else {
        this.phase = 'busy';
        this.setMessage('Isso! Continue…', '#8fbf5a', '');
        this.schedule(() => {
          this.playUci(this.solution[this.solIndex]);
          this.solIndex++;
          if (this.solIndex >= this.solution.length) this.solved(); else this.yourTurn();
        }, 500);
      }
    } else if (Chess.isMate(this.ps)) this.solved(); // outro xeque-mate também vale
    else {
      this.failed = true; this.phase = 'busy';
      if (this.mode === 'streak') this.setMessage('Não é esse lance.', '#e07a5f', '');
      else this.setMessage('Não é esse lance. Tente de novo.', '#e07a5f', 'Se quiser, vá em "Ver solução" à direita.');
      this.schedule(() => {
        this.ps = before; this.lastMove = beforeMove; this.draw(false);
        if (this.mode === 'streak') this.streakOver(); else this.phase = 'play';
      }, 800);
    }
  }

  solved() {
    this.phase = 'done';
    if (this.mode === 'streak') {
      this.score++; this.setTitle();
      this.setMessage('Certo! Próximo…', '#8fbf5a', '');
      this.streakPos++;
      this.schedule(() => this.load(), 1200);
    } else {
      this.setMessage(this.failed ? 'Resolvido, mas com erro no caminho.' : 'Muito bem! Problema resolvido.', '#8fbf5a', 'OK: próximo problema');
      this.buttonIndex = 1;
    }
    this.renderFocus();
  }

  streakOver() {
    this.phase = 'over';
    this.setMessage('Fim do streak! Você acertou ' + this.score + '.', '#e07a5f', 'OK: começar um novo streak');
    this.buttonIndex = 1;
  }

  showSolution() {
    if (this.phase !== 'play') return;
    this.failed = true; this.selected = -1; this.targets = []; this.phase = 'solution';
    this.setMessage('Mostrando a solução…', '#9a958c', '');
    const step = () => {
      if (this.solIndex < this.solution.length) { this.playUci(this.solution[this.solIndex]); this.solIndex++; }
      if (this.solIndex >= this.solution.length) { this.phase = 'done'; this.setMessage('Essa é a solução.', '#f0c674', 'OK: próximo problema'); this.buttonIndex = 1; }
      else this.schedule(step, 900);
    };
    this.schedule(step, 300);
  }

  skip() {
    if (this.skipUsed || this.phase === 'loading' || this.phase === 'over') return;
    this.skipUsed = true; this.streakPos++;
    this.load();
  }

  schedule(fn, ms) { clearTimeout(this.timer); this.timer = setTimeout(() => { fn(); this.renderFocus(); }, ms); }
  setMessage(text, color, detail) { this.messageEl.textContent = text; this.messageEl.style.color = color; this.detailEl.textContent = detail; }

  draw(animate) {
    this.board.draw({ fen: Chess.toFen(this.ps), flipped: this.flipped, lastMove: this.lastMove, id: 'puzzle' + this.puzzleId, animate, check: Chess.checkSquare(this.ps) });
    this.renderFocus();
  }

  screenSquare([row, col]) { return this.flipped ? row * 8 + (7 - col) : (7 - row) * 8 + col; }
  squareScreen(sq) { return this.flipped ? [Math.floor(sq / 8), 7 - (sq % 8)] : [7 - Math.floor(sq / 8), sq % 8]; }

  renderFocus() {
    this.board.clearOverlay();
    if (this.selected >= 0) this.board.overlayCell(this.squareScreen(this.selected), 'selection');
    for (const mv of this.targets) this.board.overlayCell(this.squareScreen(mv.to), 'dot');
    if (this.focused && this.area === 'board' && this.phase !== 'loading') this.board.overlayCell(this.cursor, 'cursor');
    this.buttons.forEach((b, i) => {
      b.classList.toggle('focus', this.focused && this.area === 'buttons' && i === this.buttonIndex);
      b.classList.toggle('disabled', this.mode === 'streak' && i === 0 && this.skipUsed);
    });
    this.hintEl.textContent = this.area === 'buttons' ? 'OK: escolher  ·  Esquerda: tabuleiro  ·  Cima: seções' : 'Setas: mover  ·  OK: peça e depois a casa  ·  Direita (na borda): botões';
  }

  handleKey(key) {
    if (this.area === 'buttons') {
      if (key === 'up') { if (this.buttonIndex === 0) return false; this.buttonIndex--; }
      else if (key === 'down') { if (this.buttonIndex < this.buttons.length - 1) this.buttonIndex++; }
      else if (key === 'left') this.area = 'board';
      else if (key === 'OK') this.pressButton(this.buttonIndex);
      else return false;
      this.renderFocus();
      return true;
    }
    const [r, c] = this.cursor;
    if (key === 'up') { if (r === 0) return false; this.cursor = [r - 1, c]; }
    else if (key === 'down') { if (r < 7) this.cursor = [r + 1, c]; }
    else if (key === 'left') { if (c > 0) this.cursor = [r, c - 1]; }
    else if (key === 'right') { if (c < 7) this.cursor = [r, c + 1]; else this.area = 'buttons'; }
    else if (key === 'OK') this.pressOk();
    else return false;
    this.renderFocus();
    return true;
  }

  pressButton(i) {
    if (this.mode === 'streak') { if (i === 0) this.skip(); else this.restart(); }
    else if (i === 0) this.showSolution(); else this.load();
  }

  pressOk() {
    if (this.phase === 'over') { this.restart(); return; }
    if (this.phase === 'done' || this.phase === 'error') { if (!(this.mode === 'streak' && this.phase === 'done')) this.load(); return; }
    if (this.phase !== 'play') return;
    const sq = this.screenSquare(this.cursor);
    const piece = this.ps.board[sq];
    const mine = piece && piece[0] === this.userColor[0];
    if (sq === this.selected) { this.selected = -1; this.targets = []; }
    else if (mine) {
      this.selected = sq;
      const seen = new Set();
      this.targets = Chess.legalMoves(this.ps, sq).filter((mv) => !seen.has(mv.to) && seen.add(mv.to));
    } else if (this.selected >= 0) {
      const expected = this.solution[this.solIndex] || '';
      const options = Chess.legalMoves(this.ps, this.selected).filter((mv) => mv.to === sq);
      // Promoção: a peça da solução, senão dama
      const chosen = options.find((mv) => expected.length > 4 && mv.promo === expected[4]) || options.find((mv) => mv.promo === 'q') || options[0];
      if (chosen) this.userMove(chosen);
    }
  }
}

// ---------- Temas (lichess.org/training/themes) ----------

class ChessThemesView {
  constructor() {
    this.themes = THEMES;
    this.root = el('div', { class: 'themes' });
    this.list = el('div');
    this.tiles = [];
    for (let i = 0; i < 32; i++) {
      const t = el('div', { class: 'theme hidden' }, [el('div', { class: 't1' }), el('div', { class: 't2' })]);
      t.style.left = (75 + (i % 4) * 446) + 'px';
      t.style.top = (150 + Math.floor(i / 4) * 108) + 'px';
      this.list.appendChild(t);
      this.tiles.push(t);
    }
    this.hint = el('div', { class: 'abs hint', style: { left: '75px', top: '1030px', width: '1770px', textAlign: 'center', fontSize: '26px' } });
    this.list.appendChild(this.hint);
    this.puzzle = new ChessPuzzleView('theme');
    this.puzzle.root.classList.add('hidden');
    this.root.append(this.list, this.puzzle.root);
    this.focusIndex = 0; this.firstRow = 0; this.open = false; this.focused = true;
    this.render();
  }
  activate() { if (this.open) this.puzzle.activate(); }
  deactivate() { this.puzzle.deactivate(); }
  setFocused(f) { this.focused = f; this.puzzle.setFocused(f); this.render(); }

  render() {
    this.tiles.forEach((t, i) => {
      const th = this.themes[this.firstRow * 4 + i];
      t.classList.toggle('hidden', !th);
      if (!th) return;
      t.children[0].textContent = th.name; t.children[1].textContent = th.group;
      t.classList.toggle('focus', this.focused && this.firstRow * 4 + i === this.focusIndex);
    });
    this.hint.textContent = this.focused ? 'OK: resolver problemas do tema  ·  Cima (na primeira linha): seções' : '';
  }

  handleKey(key) {
    if (this.open) {
      if (this.puzzle.handleKey(key)) return true;
      if (key === 'back') { this.open = false; this.puzzle.deactivate(); this.puzzle.root.classList.add('hidden'); this.list.classList.remove('hidden'); this.render(); return true; }
      return false;
    }
    const count = this.themes.length, col = this.focusIndex % 4;
    if (key === 'up') { if (this.focusIndex < 4) return false; this.focusIndex -= 4; }
    else if (key === 'down') { if (this.focusIndex + 4 < count) this.focusIndex += 4; else if (Math.floor(this.focusIndex / 4) < Math.floor((count - 1) / 4)) this.focusIndex = count - 1; }
    else if (key === 'left') { if (col > 0) this.focusIndex--; }
    else if (key === 'right') { if (col < 3 && this.focusIndex + 1 < count) this.focusIndex++; }
    else if (key === 'OK') {
      const th = this.themes[this.focusIndex];
      this.open = true;
      this.list.classList.add('hidden'); this.puzzle.root.classList.remove('hidden');
      this.puzzle.angle = th.key; this.puzzle.angleName = th.name;
      this.puzzle.setFocused(this.focused);
      this.puzzle.restart();
      return true;
    } else return false;
    const row = Math.floor(this.focusIndex / 4);
    if (row < this.firstRow) this.firstRow = row;
    if (row >= this.firstRow + 8) this.firstRow = row - 7;
    this.render();
    return true;
  }
}

const THEMES = [
  ['Recomendados', 'mix', 'Mistura saudável'], ['Recomendados', 'opening', 'Abertura'], ['Recomendados', 'middlegame', 'Meio-jogo'], ['Recomendados', 'endgame', 'Finais'],
  ['Mates', 'mate', 'Xeque-mate'], ['Mates', 'mateIn1', 'Mate em 1'], ['Mates', 'mateIn2', 'Mate em 2'], ['Mates', 'mateIn3', 'Mate em 3'], ['Mates', 'mateIn4', 'Mate em 4'], ['Mates', 'mateIn5', 'Mate em 5 ou mais'],
  ['Mates', 'backRankMate', 'Mate do corredor'], ['Mates', 'smotheredMate', 'Mate de Philidor (mate sufocado)'], ['Mates', 'anastasiaMate', 'Mate Anastasia'], ['Mates', 'arabianMate', 'Mate árabe'], ['Mates', 'hookMate', 'Mate gancho'], ['Mates', 'bodenMate', 'Mate de Boden'], ['Mates', 'doubleBishopMate', 'Mate de dois bispos'], ['Mates', 'dovetailMate', 'Mate de Cozio'],
  ['Motivos', 'fork', 'Garfo (ou duplo)'], ['Motivos', 'pin', 'Cravada'], ['Motivos', 'skewer', 'Raio X'], ['Motivos', 'discoveredAttack', 'Ataque descoberto'], ['Motivos', 'doubleCheck', 'Xeque duplo'], ['Motivos', 'sacrifice', 'Sacrifício'], ['Motivos', 'hangingPiece', 'Peça pendurada'], ['Motivos', 'trappedPiece', 'Peça presa'], ['Motivos', 'exposedKing', 'Rei exposto'], ['Motivos', 'kingsideAttack', 'Ataque na ala do Rei'], ['Motivos', 'queensideAttack', 'Ataque na ala da dama'], ['Motivos', 'advancedPawn', 'Peão avançado'], ['Motivos', 'promotion', 'Promoção'], ['Motivos', 'attackingF2F7', 'Atacando f2 ou f7'],
  ['Avançados', 'deflection', 'Desvio'], ['Avançados', 'attraction', 'Atração'], ['Avançados', 'clearance', 'Lance útil'], ['Avançados', 'interference', 'Interferência'], ['Avançados', 'intermezzo', 'Lance intermediário'], ['Avançados', 'quietMove', 'Lance de preparação'], ['Avançados', 'xRayAttack', 'Ataque em raio X'], ['Avançados', 'zugzwang', 'Zugzwang'], ['Avançados', 'defensiveMove', 'Movimento defensivo'], ['Avançados', 'capturingDefender', 'Capture o defensor'], ['Avançados', 'underPromotion', 'Subpromoção'], ['Avançados', 'enPassant', 'En passant'], ['Avançados', 'castling', 'Roque'],
  ['Finais', 'rookEndgame', 'Finais de torres'], ['Finais', 'pawnEndgame', 'Finais de peões'], ['Finais', 'bishopEndgame', 'Finais de bispo'], ['Finais', 'knightEndgame', 'Finais de cavalo'], ['Finais', 'queenEndgame', 'Finais de dama'], ['Finais', 'queenRookEndgame', 'Finais de dama e torre'],
  ['Duração', 'oneMove', 'Problema de um lance'], ['Duração', 'short', 'Problema curto'], ['Duração', 'long', 'Problema longo'], ['Duração', 'veryLong', 'Problema muito longo'],
  ['Objetivo', 'crushing', 'Punindo'], ['Objetivo', 'advantage', 'Vantagem'], ['Objetivo', 'equality', 'Igualdade'],
  ['Origem', 'master', 'Partidas de mestres'], ['Origem', 'masterVsMaster', 'Partidas de mestre vs mestre'], ['Origem', 'superGM', 'Super partidas de GMs'],
].map(([group, key, name]) => ({ group, key, name }));

// ---------- Estudos do lichess (por autor; PGN com comentários, setas e círculos) ----------

const StudyPgn = {
  // PGN do estudo -> capítulos (texto de cada um)
  split(text) { return text.replace(/\r/g, '').trim().split(/\n\s*\n(?=\[Event )/); },
  headers(chapter) {
    const blank = chapter.indexOf('\n\n');
    const part = blank >= 0 ? chapter.slice(0, blank) : chapter;
    const h = {};
    for (const m of part.matchAll(/^\[(\w+) "(.*)"\]\s*$/gm)) h[m[1]] = m[2].replace(/\\"/g, '"');
    return h;
  },
  // Linha principal: [{ ply, san, uci, fen, comment, shapes, capture }]
  mainline(chapter) {
    const h = StudyPgn.headers(chapter);
    const blank = chapter.indexOf('\n\n');
    const movetext = blank >= 0 ? chapter.slice(blank + 2) : '';
    let ps = Chess.parse(h.FEN || Chess.START);
    const nodes = [{ ply: 0, san: '', uci: '', fen: Chess.toFen(ps), comment: '', shapes: [], capture: false }];
    let depth = 0, ply = 0, stopped = false;
    for (const m of movetext.matchAll(/\{[^}]*\}|\(|\)|\$\d+|\d+\.+|1-0|0-1|1\/2-1\/2|\*|[^\s(){}$]+/g)) {
      const tok = m[0];
      if (tok === '(') depth++;
      else if (tok === ')') depth--;
      else if (depth > 0 || stopped) continue;
      else if (tok[0] === '{') StudyPgn.comment(nodes[nodes.length - 1], tok.slice(1, -1));
      else if (tok[0] === '$' || ['*', '1-0', '0-1', '1/2-1/2'].includes(tok) || /^\d+\.+$/.test(tok)) continue;
      else {
        const mv = Chess.sanMove(ps, tok);
        if (!mv) { stopped = true; continue; }
        ps = Chess.apply(ps, mv);
        nodes.push({ ply: ++ply, san: tok.replace(/[!?]/g, ''), uci: Chess.moveUci(mv), fen: Chess.toFen(ps), comment: '', shapes: [], capture: ps.captured });
      }
    }
    return { name: stripSymbols(h.ChapterName || ''), orientation: h.Orientation || 'white', nodes };
  },
  comment(node, text) {
    for (const c of text.matchAll(/\[%cal ([^\]]*)\]/g)) for (const item of c[1].split(',')) { const s = item.trim(); if (s.length >= 5) node.shapes.push({ brush: s[0], orig: s.slice(1, 3), dest: s.slice(3, 5) }); }
    for (const c of text.matchAll(/\[%csl ([^\]]*)\]/g)) for (const item of c[1].split(',')) { const s = item.trim(); if (s.length >= 3) node.shapes.push({ brush: s[0], orig: s.slice(1, 3) }); }
    const clean = stripSymbols(text.replace(/\[%[^\]]*\]/g, ''));
    if (clean) node.comment = node.comment ? node.comment + '\n\n' + clean : clean;
  },
};

class ChessStudyView {
  constructor() {
    this.authors = [['lichess', 'Lichess'], ['Bosburp', 'Bosburp'], ['NoseKnowsAll', 'NoseKnowsAll'], ['EricRosen', 'Eric Rosen']];
    this.root = el('div', { class: 'study' });
    this.list = el('div');
    this.tabs = new Tabs(this.authors.map((a) => a[1]), { small: true, style: { left: '75px', top: '92px' } });
    this.listMessage = el('div', { class: 'message' });
    this.rows = [];
    this.list.append(this.tabs.root, this.listMessage);
    for (let i = 0; i < 8; i++) {
      const row = el('div', { class: 'row hidden' }, [el('div', { class: 't1' }), el('div', { class: 't2' })]);
      row.style.top = (170 + i * 108) + 'px';
      this.list.appendChild(row);
      this.rows.push(row);
    }
    this.viewer = el('div', { class: 'hidden' });
    this.board = new Board('chess', 880);
    Object.assign(this.board.root.style, { position: 'absolute', left: '60px', top: '150px' });
    const panel = (top, cls, extra = {}) => { const d = el('div', { class: 'panel ' + cls }); d.style.top = top + 'px'; Object.assign(d.style, extra); return d; };
    this.nameEl = panel(140, 'big', { fontSize: '40px', maxHeight: '110px', overflow: 'hidden' });
    this.chapterEl = panel(250, 'sub');
    this.moveEl = panel(340, 'moveinfo history', { fontSize: '34px' });
    this.commentEl = panel(400, 'comment', { height: '540px' });
    const hint = panel(960, 'hint'); hint.textContent = 'Esquerda / direita: lances  ·  Cima / baixo: capítulos  ·  Voltar: lista';
    this.viewer.append(el('div', { class: 'frame', style: { left: '52px', top: '142px', width: '896px', height: '896px' } }), this.board.root, this.nameEl, this.chapterEl, this.moveEl, this.commentEl, hint);
    this.root.append(this.list, this.viewer);
    this.authorIndex = 0; this.studies = []; this.focusArea = 'list'; this.focusIndex = 0; this.firstRow = 0;
    this.mode = 'list'; this.loaded = false; this.focused = true; this.snapshot = null; this.refreshed = {};
  }

  async activate() {
    if (this.loaded) return;
    this.loaded = true;
    // Lista embutida (a API demora ~20 s); a atualizada chega depois
    this.snapshot = window.STUDIES || {};
    this.loadAuthor();
  }
  deactivate() {}
  setFocused(f) { this.focused = f; this.renderRows(); }

  loadAuthor() {
    const user = this.authors[this.authorIndex][0];
    this.studies = (this.snapshot && this.snapshot[user]) || [];
    this.focusIndex = 0; this.firstRow = 0;
    this.listMessage.textContent = this.studies.length ? '' : 'Carregando os estudos…';
    this.renderRows();
    if (this.refreshed[user]) return;
    Net.ndjson(Lichess.BASE + '/api/study/by/' + user).then((list) => {
      if (!list) { if (!this.studies.length) this.listMessage.textContent = 'Não consegui carregar os estudos.'; return; }
      const fresh = list.filter((d) => d.id && !/^(Round|Game|Board) \d+/.test(d.name)).map((d) => ({ id: d.id, name: d.name, updatedAt: d.updatedAt }));
      this.refreshed[user] = true;
      if (this.snapshot) this.snapshot[user] = fresh;
      if (this.authors[this.authorIndex][0] !== user) return;
      const focusedId = this.studies[this.focusIndex] && this.studies[this.focusIndex].id;
      this.studies = fresh;
      this.focusIndex = Math.max(0, fresh.findIndex((s) => s.id === focusedId));
      if (this.focusIndex < this.firstRow || this.focusIndex >= this.firstRow + 8) this.firstRow = this.focusIndex;
      this.listMessage.textContent = '';
      this.renderRows();
    });
  }

  renderRows() {
    this.tabs.index = this.authorIndex;
    this.tabs.focused = this.focused && this.focusArea === 'tabs';
    this.tabs.render();
    this.rows.forEach((row, i) => {
      const s = this.studies[this.firstRow + i];
      row.classList.toggle('hidden', !s);
      if (!s) return;
      row.children[0].textContent = stripSymbols(s.name);
      row.children[1].textContent = this.authors[this.authorIndex][1] + '  ·  atualizado em ' + formatDate(s.updatedAt);
      row.classList.toggle('focus', this.focused && this.focusArea === 'list' && this.firstRow + i === this.focusIndex);
    });
  }

  async openStudy(s) {
    this.mode = 'viewer';
    const study = this.study = { id: s.id, name: stripSymbols(s.name), chapters: [] };
    this.chapterIndex = 0; this.nodes = [];
    this.list.classList.add('hidden'); this.viewer.classList.remove('hidden');
    this.nameEl.textContent = study.name; this.chapterEl.textContent = ''; this.moveEl.textContent = '';
    this.commentEl.textContent = 'Carregando o estudo…';
    this.board.draw({ fen: '8/8/8/8/8/8/8/8 w - - 0 1' });
    this.board.clearOverlay();
    const text = await Net.text(Lichess.BASE + '/api/study/' + s.id + '.pgn', 'application/x-chess-pgn');
    if (this.study !== study) return;
    if (!text) { this.commentEl.textContent = 'Não consegui carregar o estudo. Voltar: lista'; return; }
    study.chapters = StudyPgn.split(text);
    this.loadChapter(0);
  }

  closeStudy() { this.mode = 'list'; this.viewer.classList.add('hidden'); this.list.classList.remove('hidden'); this.study = null; this.renderRows(); }

  loadChapter(i) {
    this.chapterIndex = i;
    const ch = StudyPgn.mainline(this.study.chapters[i]);
    this.nodes = ch.nodes; this.flipped = ch.orientation === 'black'; this.nodeIndex = 0;
    this.chapterEl.textContent = 'Capítulo ' + (i + 1) + ' de ' + this.study.chapters.length + (ch.name ? '  ·  ' + ch.name : '');
    this.showNode(false);
  }

  showNode(animate) {
    if (!this.nodes.length) return;
    const node = this.nodes[this.nodeIndex];
    this.board.draw({ fen: node.fen, flipped: this.flipped, lastMove: node.uci, id: 'study' + this.study.id + this.chapterIndex, animate });
    const total = this.nodes.length - 1;
    if (this.nodeIndex === 0) this.moveEl.textContent = 'Posição inicial' + (total ? '  ·  ' + total + ' lances' : '');
    else {
      const parts = node.fen.split(' ');
      let number = parseInt(parts[5], 10);
      let dots = '... ';
      if (parts[1] === 'b') dots = '. '; else number--;
      this.moveEl.textContent = number + dots + node.san + '  ·  lance ' + this.nodeIndex + ' de ' + total;
    }
    this.commentEl.textContent = node.comment;
    this.board.clearOverlay();
    this.board.drawShapes(node.shapes, this.flipped);
  }

  handleKey(key) {
    if (this.mode === 'viewer') return this.viewerKey(key);
    const count = this.studies.length;
    if (this.focusArea === 'tabs') {
      if (key === 'left' && this.authorIndex > 0) { this.authorIndex--; this.loadAuthor(); }
      else if (key === 'right' && this.authorIndex < this.authors.length - 1) { this.authorIndex++; this.loadAuthor(); }
      else if ((key === 'down' || key === 'OK') && count > 0) this.focusArea = 'list';
      else return key !== 'back' && key !== 'up';
      this.renderRows();
      return true;
    }
    if (key === 'up') { if (this.focusIndex === 0) { this.focusArea = 'tabs'; this.renderRows(); return true; } this.focusIndex--; }
    else if (key === 'down') { if (this.focusIndex < count - 1) this.focusIndex++; }
    else if (key === 'OK') { if (count) this.openStudy(this.studies[this.focusIndex]); return true; }
    else if (key === 'back') return false;
    else return key === 'left' || key === 'right';
    if (this.focusIndex < this.firstRow) this.firstRow = this.focusIndex;
    if (this.focusIndex >= this.firstRow + 8) this.firstRow = this.focusIndex - 7;
    this.renderRows();
    return true;
  }

  viewerKey(key) {
    if (key === 'back') { this.closeStudy(); return true; }
    const last = this.nodes.length - 1;
    if (key === 'right' || key === 'OK') {
      if (this.nodeIndex < last) { this.nodeIndex++; this.showNode(true); Sound.play(this.nodes[this.nodeIndex].capture ? 'chess_capture' : 'chess_move'); }
    } else if (key === 'left') {
      if (this.nodeIndex > 0) { this.nodeIndex--; this.showNode(false); if (this.nodeIndex > 0) Sound.play(this.nodes[this.nodeIndex].capture ? 'chess_capture' : 'chess_move'); }
    } else if (key === 'up') { if (this.study && this.chapterIndex > 0 && this.study.chapters.length) this.loadChapter(this.chapterIndex - 1); }
    else if (key === 'down') { if (this.study && this.chapterIndex < this.study.chapters.length - 1) this.loadChapter(this.chapterIndex + 1); }
    else return false;
    return true;
  }
}
