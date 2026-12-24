// Telas genéricas: escolha do site, casa com seções, grade ao vivo e partida em foco.
// As partes específicas de cada site ficam em draughts-site.js e chess-site.js.
'use strict';

// ---------- Abas (barra de seções, canais, autores) ----------

class Tabs {
  constructor(labels, opts = {}) {
    this.root = el('div', { class: 'tabs' });
    Object.assign(this.root.style, opts.style || {});
    this.items = labels.map((label) => {
      const t = el('div', { class: 'tab' + (opts.small ? ' small' : ''), text: label });
      this.root.appendChild(t);
      return t;
    });
    this.index = 0;
    this.focused = false;
  }
  setLabel(i, text) { this.items[i].textContent = text; }
  render() {
    this.items.forEach((t, i) => {
      t.classList.toggle('selected', i === this.index && !t.classList.contains('sound'));
      t.classList.toggle('focus', this.focused && i === this.index);
    });
  }
}

// ---------- Escolha do site ----------

class Chooser {
  constructor(homes, onOpen) {
    this.homes = homes;
    this.onOpen = onOpen;
    this.root = el('div', { class: 'chooser' });
    this.root.appendChild(el('h1', { text: 'O que vamos ver hoje?' }));
    this.cards = homes.map((h, i) => {
      const card = el('div', { class: 'card' }, [el('img', { src: h.image }), el('div', { class: 'name', text: h.name }), el('div', { class: 'text', text: h.text })]);
      card.style.left = (310 + i * 680) + 'px';
      this.root.appendChild(card);
      return card;
    });
    this.root.appendChild(el('div', { class: 'hint', text: 'Esquerda / direita: escolher  ·  OK: abrir  ·  Voltar (dentro): trocar de site' }));
    this.index = Prefs.get('home', 'draughts') === 'chess' ? 1 : 0;
    this.render();
  }
  render() { this.cards.forEach((c, i) => c.classList.toggle('focus', i === this.index)); }
  handleKey(key) {
    if (key === 'left' && this.index > 0) this.index--;
    else if (key === 'right' && this.index < this.homes.length - 1) this.index++;
    else if (key === 'OK') { this.onOpen(this.index); return true; }
    else return key !== 'back';
    this.render();
    return true;
  }
}

// ---------- Casa de um site ----------
// site = { name, sections: [{ label, view }], game: GameView }; sections[0] é a grade ao vivo.

class Home {
  constructor(site) {
    this.site = site;
    this.root = el('div', { class: 'home hidden' });
    this.header = el('div', { class: 'header' }, [el('div', { class: 'title', text: site.name })]);
    this.tabs = new Tabs(site.sections.map((s) => s.label).concat([Sound.label()]), { style: { left: site.tabsLeft + 'px', top: '18px' } });
    this.soundTab = this.tabs.items[this.tabs.items.length - 1];
    this.soundTab.classList.add('sound');
    this.header.appendChild(this.tabs.root);
    this.root.appendChild(this.header);
    this.section = 0;
    this.onSections = false;
    for (const s of site.sections) { s.view.root.classList.add('hidden'); this.root.appendChild(s.view.root); }
    this.root.appendChild(site.game.root);
    site.game.root.classList.add('hidden');
    this.grid = site.sections[0].view;
    this.grid.onSelect = (ref) => this.openGame(ref);
    document.addEventListener('soundchange', () => { this.soundTab.textContent = Sound.label(); });
  }

  activate() { this.root.classList.remove('hidden'); this.showSection(); }
  deactivate() {
    this.root.classList.add('hidden');
    for (const s of this.site.sections) s.view.deactivate();
    if (!this.site.game.root.classList.contains('hidden')) this.closeGame();
  }

  showSection() {
    this.site.sections.forEach((s, i) => {
      const current = i === this.section;
      s.view.root.classList.toggle('hidden', !current);
      if (current) s.view.activate(); else s.view.deactivate();
    });
    this.renderTabs();
  }

  renderTabs() {
    this.tabs.focused = this.onSections;
    this.tabs.index = this.tabIndex !== undefined && this.onSections ? this.tabIndex : this.section;
    this.tabs.render();
    // a aba da seção atual continua marcada enquanto o foco está no som
    this.tabs.items[this.section].classList.add('selected');
    for (const s of this.site.sections) s.view.setFocused(!this.onSections);
  }

  openGame(ref) {
    this.grid.deactivate();
    this.grid.root.classList.add('hidden');
    this.header.classList.add('hidden');
    this.site.game.root.classList.remove('hidden');
    this.site.game.open(ref);
  }

  closeGame() {
    this.site.game.close();
    this.site.game.root.classList.add('hidden');
    this.header.classList.remove('hidden');
    this.grid.root.classList.remove('hidden');
    this.grid.activate();
  }

  handleKey(key) {
    if (!this.site.game.root.classList.contains('hidden')) {
      if (key === 'back') { this.closeGame(); return true; }
      return this.site.game.handleKey(key);
    }
    if (this.onSections) {
      const count = this.site.sections.length;
      let i = this.tabIndex !== undefined ? this.tabIndex : this.section;
      if (key === 'left' && i > 0) i--;
      else if (key === 'right' && i < count) i++;
      else if (key === 'OK' && i === count) { Sound.toggle(); return true; }
      else if (key === 'down' || key === 'OK') { this.onSections = false; this.tabIndex = undefined; this.renderTabs(); return true; }
      else if (key === 'back') return false;
      else return true;
      this.tabIndex = i;
      if (i < count && i !== this.section) { this.section = i; this.showSection(); }
      this.renderTabs();
      return true;
    }
    if (this.site.sections[this.section].view.handleKey(key)) return true;
    if (key === 'up') { this.onSections = true; this.tabIndex = this.section; this.renderTabs(); return true; }
    return false;
  }
}

// ---------- Grade ao vivo ----------
// config = { channels, boardKind, watch(channel, onList, onError) -> { stop() } }
// onList recebe a lista já com as posições fixas (SlotKeeper).

class GridView {
  constructor(config) {
    this.config = config;
    this.root = el('div', { class: 'grid' });
    this.tabs = new Tabs(config.channels.map((c) => c.label), { small: true, style: { left: '75px', top: '92px', gap: '0' } });
    this.tabs.items.forEach((t) => { t.style.width = Math.floor(1770 / config.channels.length) + 'px'; t.style.textAlign = 'center'; t.style.padding = '0'; });
    this.root.appendChild(this.tabs.root);
    this.message = el('div', { class: 'message' });
    this.root.appendChild(this.message);
    this.columns = 5;
    this.tiles = [];
    for (let i = 0; i < 15; i++) {
      const tile = el('div', { class: 'tile hidden' });
      tile.style.left = (75 + (i % 5) * 360) + 'px';
      tile.style.top = (168 + Math.floor(i / 5) * 300) + 'px';
      const board = new Board(config.boardKind, 220);
      const parts = {
        topName: el('div', { class: 'line', style: { left: '12px', top: '0', width: '228px' } }),
        topClock: el('div', { class: 'line clock', style: { left: '240px', top: '0', width: '78px' } }),
        bottomName: el('div', { class: 'line', style: { left: '12px', top: '254px', width: '228px' } }),
        bottomClock: el('div', { class: 'line clock', style: { left: '240px', top: '254px', width: '78px' } }),
        result: el('div', { class: 'result hidden' }),
      };
      tile.append(board.root, parts.topName, parts.topClock, parts.bottomName, parts.bottomClock, parts.result);
      this.root.appendChild(tile);
      this.tiles.push({ tile, board, ...parts });
    }
    this.channelIndex = 0;
    this.games = [];
    this.focusArea = 'grid';
    this.focusIndex = 0;
    this.focused = true;
    this.active = false;
    this.stamp = Date.now();
    setInterval(() => this.updateClocks(), 500);
    this.render();
  }

  get channel() { return this.config.channels[this.channelIndex].key; }

  activate() {
    if (this.active) return;
    this.active = true;
    this.startWatch();
  }
  deactivate() {
    this.active = false;
    if (this.watcher) this.watcher.stop();
    this.watcher = null;
  }
  setFocused(f) { this.focused = f; this.renderFocus(); }

  startWatch() {
    if (this.watcher) this.watcher.stop();
    const channel = this.channel;
    this.loading = true;
    this.render();
    this.watcher = this.config.watch(channel, (list) => {
      if (channel !== this.channel || !this.active) return;
      this.loading = false;
      this.games = list.slice(0, 15);
      this.stamp = Date.now();
      this.render();
    }, (err) => { if (!this.games.length) this.message.textContent = err; });
  }

  changeChannel(i) {
    this.channelIndex = i;
    this.games = [];
    this.focusIndex = 0;
    this.render();
    if (this.active) this.startWatch();
  }

  render() {
    const count = this.games.length;
    if (this.focusIndex >= count) this.focusIndex = Math.max(0, count - 1);
    if (count === 0 && this.focusArea === 'grid') { this.focusArea = 'tabs'; this.autoTabs = true; }
    else if (count > 0 && this.autoTabs) { this.focusArea = 'grid'; this.autoTabs = false; }
    this.tiles.forEach((t, i) => {
      const g = this.games[i];
      t.tile.classList.toggle('hidden', !g);
      if (!g) return;
      const top = otherColor(g.orientation);
      t.topName.textContent = g[top];
      t.bottomName.textContent = g[g.orientation];
      t.board.draw(this.config.boardPosition(g));
      t.tile.classList.toggle('finished', !!g.finished);
      t.result.classList.toggle('hidden', !g.finished);
      t.result.textContent = g.result || '';
    });
    this.message.textContent = count > 0 ? '' : this.loading ? 'Carregando…' : 'Nenhuma partida ao vivo em ' + this.config.channels[this.channelIndex].label + ' agora';
    this.updateClocks();
    this.renderFocus();
  }

  updateClocks() {
    const elapsed = (Date.now() - this.stamp) / 1000;
    this.games.forEach((g, i) => {
      const t = this.tiles[i];
      const top = otherColor(g.orientation);
      for (const [label, color] of [[t.topClock, top], [t.bottomClock, g.orientation]]) {
        let seconds = g['clock' + color];
        if (seconds === undefined || seconds < 0) { label.textContent = ''; continue; }
        const running = g.turn === color && !g.finished;
        if (running) seconds -= elapsed;
        label.classList.toggle('active', running);
        label.textContent = formatClock(seconds);
      }
    });
  }

  renderFocus() {
    this.tabs.index = this.channelIndex;
    this.tabs.focused = this.focused && this.focusArea === 'tabs';
    this.tabs.render();
    this.tiles.forEach((t, i) => t.tile.classList.toggle('focus', this.focused && this.focusArea === 'grid' && i === this.focusIndex));
  }

  handleKey(key) {
    const count = this.games.length;
    if (this.focusArea === 'tabs') {
      if (key === 'left' && this.channelIndex > 0) this.changeChannel(this.channelIndex - 1);
      else if (key === 'right' && this.channelIndex < this.config.channels.length - 1) this.changeChannel(this.channelIndex + 1);
      else if ((key === 'down' || key === 'OK') && count > 0) { this.focusArea = 'grid'; this.autoTabs = false; }
      else return key !== 'back' && key !== 'up';
      this.renderFocus();
      return true;
    }
    const col = this.focusIndex % this.columns;
    if (key === 'left' && col > 0) this.focusIndex--;
    else if (key === 'right' && col < this.columns - 1 && this.focusIndex + 1 < count) this.focusIndex++;
    else if (key === 'up') {
      if (this.focusIndex >= this.columns) this.focusIndex -= this.columns;
      else { this.focusArea = 'tabs'; this.autoTabs = false; }
    } else if (key === 'down' && this.focusIndex + this.columns < count) this.focusIndex += this.columns;
    else if (key === 'OK' && this.focusIndex < count) {
      const g = this.games[this.focusIndex];
      if (this.onSelect) this.onSelect({ id: g.id, color: g.orientation, channel: this.channel });
      return true;
    } else if (key === 'back') return false;
    this.renderFocus();
    return true;
  }
}

// Mantém cada partida na mesma posição da grade; a que sai da lista continua na
// tela com o resultado até uma nova ocupar o lugar (como no site).
class SlotKeeper {
  constructor(finish) { this.slots = []; this.finish = finish; this.max = 15; }
  async update(live) {
    const byId = new Map(live.map((g) => [g.id, g]));
    const shown = new Set();
    const jobs = [];
    this.slots.forEach((slot, i) => {
      shown.add(slot.id);
      if (byId.has(slot.id)) this.slots[i] = byId.get(slot.id);
      else if (!slot.finished) {
        slot.finished = true;
        slot.result = 'Encerrada';
        slot.finishedAt = Date.now();
        jobs.push(this.finish(slot));
      }
    });
    for (const g of live) {
      if (shown.has(g.id)) continue;
      if (this.slots.length < this.max) { this.slots.push(g); continue; }
      let oldest = -1;
      this.slots.forEach((s, i) => { if (s.finished && (oldest < 0 || s.finishedAt < this.slots[oldest].finishedAt)) oldest = i; });
      if (oldest >= 0) this.slots[oldest] = g;
    }
    await Promise.all(jobs);
    return this.slots;
  }
}

// Repete uma consulta enquanto ativa: fn() devolve uma Promise; espera "gap" ms
// entre consultas. kick() antecipa a próxima consulta.
function poller(fn, gap) {
  let stopped = false, wake = null;
  (async () => {
    while (!stopped) {
      try { await fn(); } catch (e) { console.log('consulta falhou', e); }
      if (stopped) break;
      await new Promise((resolve) => { wake = resolve; setTimeout(resolve, typeof gap === 'function' ? gap() : gap); });
      wake = null;
    }
  })();
  return { stop() { stopped = true; if (wake) wake(); }, kick() { if (wake) wake(); } };
}

// Socket ao vivo de uma partida (mesmo protocolo dos sites): entrega cada lance
// em onMove(d) e avisa o fim da partida em onEnd(). Reconecta se cair.
function liveSocket(url, onMove, onEnd, onStatus) {
  let stopped = false, sock = null, ping = null;
  const connect = () => {
    if (stopped) return;
    sock = openSocket(url + (url.includes('?') ? '&' : '?') + 'sri=tv' + Math.random().toString(36).slice(2, 10), {}, (type, data) => {
      if (type === 'open') {
        if (onStatus) onStatus(true);
        clearInterval(ping);
        ping = setInterval(() => sock && sock.send('null'), 2000);
      } else if (type === 'message') {
        if (data === '0') return;
        let msg;
        try { msg = JSON.parse(data); } catch (e) { return; }
        const list = msg.t === 'b' ? msg.d : [msg];
        for (const m of list || []) {
          if (m.t === 'move' && m.d) onMove(m.d);
          else if (m.t === 'end' || m.t === 'endData') onEnd();
        }
      } else if (type === 'close' || type === 'error') {
        clearInterval(ping);
        if (onStatus) onStatus(false);
        if (!stopped && type === 'close') setTimeout(connect, 3000);
      }
    });
  };
  connect();
  return { stop() { stopped = true; clearInterval(ping); if (sock) sock.close(); } };
}

// ---------- Partida em foco ----------
// config = { name, boardKind, watch(ref, onState, onError) -> { stop() }, moveSound, captureSound }
// state = { id, fen, lastMove, size, orientation, turn, status, winner, white/black {name, rating},
//           clockWhite, clockBlack, clockRunning, steps [{ ply, san, uci, fen, pending }], check,
//           description, statusLabel }

class GameView {
  constructor(config) {
    this.config = config;
    this.root = el('div', { class: 'game' });
    const frame = el('div', { class: 'frame', style: { left: '52px', top: '32px', width: '1016px', height: '1016px' } });
    this.board = new Board(config.boardKind, 1000);
    this.board.root.style.position = 'absolute';
    this.board.root.style.left = '60px';
    this.board.root.style.top = '40px';
    const p = (top, cls, extra = {}) => el('div', { class: 'abs ' + cls, style: Object.assign({ left: '1140px', top: top + 'px', width: '720px' }, extra) });
    this.title = p(44, 'big', { fontSize: '60px' }); this.title.textContent = config.name;
    this.soundInfo = p(64, 'hint', { left: '1460px', width: '400px', textAlign: 'right', fontSize: '28px' });
    this.info = p(130, 'sub');
    this.topName = p(225, 'name');
    this.topRating = p(288, 'sub');
    this.topClock = p(345, 'clockbox', { width: '340px' });
    this.status = p(515, 'status');
    this.bottomClock = p(640, 'clockbox', { width: '340px' });
    this.bottomName = p(795, 'name');
    this.bottomRating = p(858, 'sub');
    this.moveInfo = p(925, 'moveinfo');
    this.hint = p(985, 'hint', { width: '760px' });
    this.root.append(frame, this.board.root, this.title, this.soundInfo, this.info, this.topName, this.topRating, this.topClock, this.status, this.bottomClock, this.bottomName, this.bottomRating, this.moveInfo, this.hint);
    this.updateSound();
    document.addEventListener('soundchange', () => this.updateSound());
    setInterval(() => this.updateClocks(), 250);
    this.replayTimer = null;
  }

  updateSound() { this.soundInfo.textContent = Sound.label() + ' (Menu)'; }

  open(ref) {
    this.ref = ref;
    this.state = null;
    this.viewIndex = null;
    this.liveIndex = null;
    clearInterval(this.replayTimer); this.replayTimer = null;
    for (const n of [this.topName, this.topRating, this.topClock, this.bottomName, this.bottomRating, this.bottomClock, this.info, this.moveInfo, this.hint]) n.textContent = '';
    this.topClock.className = this.bottomClock.className = 'abs clockbox';
    this.board.draw({ fen: this.config.boardKind === 'chess' ? '8/8/8/8/8/8/8/8 w - - 0 1' : 'W:W:B', size: 10 });
    this.status.textContent = 'Carregando a partida…';
    this.watcher = this.config.watch(ref, (s) => this.onState(s), (err) => { this.status.textContent = err; });
  }

  close() {
    if (this.watcher) this.watcher.stop();
    this.watcher = null;
    clearInterval(this.replayTimer); this.replayTimer = null;
    this.ref = null;
  }

  lastIndex() { return this.state && this.state.steps && this.state.steps.length ? this.state.steps.length - 1 : 0; }

  onState(s) {
    if (!this.ref || s.id !== this.ref.id) return;
    this.state = s;
    this.stamp = Date.now();
    const last = this.lastIndex();
    if (this.liveIndex === null || this.liveIndex > last) {
      // Partida acabou de abrir: vai direto para a posição atual, sem som
      this.liveIndex = last;
      if (this.viewIndex === null) this.showPosition(false);
    } else if (this.viewIndex !== null) {
      this.liveIndex = last;
      this.updateMoveInfo();
    } else if (last > this.liveIndex) {
      // Lances novos: um de cada vez; se ficou muito para trás, pula para perto do fim
      if (last - this.liveIndex > 6) this.liveIndex = last - 3;
      if (!this.replayTimer) {
        this.replayStep();
        if (this.liveIndex < last) this.replayTimer = setInterval(() => this.replayStep(), 300);
      }
    } else {
      this.showPosition(false);
    }

    const bottom = s.orientation, top = otherColor(bottom);
    this.topName.textContent = s[top].name;
    this.topRating.textContent = this.playerLine(top, s[top].rating);
    this.bottomName.textContent = s[bottom].name;
    this.bottomRating.textContent = this.playerLine(bottom, s[bottom].rating);
    this.info.textContent = s.description || '';
    this.status.textContent = s.statusLabel || '';
    this.updateClocks();
  }

  replayStep() {
    const last = this.lastIndex();
    if (this.viewIndex !== null || this.liveIndex >= last) { clearInterval(this.replayTimer); this.replayTimer = null; return; }
    this.liveIndex++;
    this.showPosition(true);
    this.playSound(this.state.steps[this.liveIndex]);
    if (this.liveIndex >= last) { clearInterval(this.replayTimer); this.replayTimer = null; }
  }

  playSound(entry) {
    if (!entry || !entry.ply) return;
    Sound.play(entry.capture || (entry.san || '').includes('x') ? this.config.captureSound : this.config.moveSound);
  }

  playerLine(color, rating) { return (color === 'white' ? 'Brancas' : 'Pretas') + (rating ? '  ·  ' + rating : ''); }

  updateClocks() {
    const s = this.state;
    if (!s) return;
    const elapsed = (Date.now() - this.stamp) / 1000;
    const bottom = s.orientation;
    for (const [box, color] of [[this.topClock, otherColor(bottom)], [this.bottomClock, bottom]]) {
      let seconds = color === 'white' ? s.clockWhite : s.clockBlack;
      if (seconds === undefined || seconds < 0) { box.textContent = '—'; box.className = 'abs clockbox'; continue; }
      const active = s.clockRunning && isPlaying(s.status) && s.turn === color;
      if (active) seconds -= elapsed;
      box.className = 'abs clockbox' + (active ? (seconds < 20 ? ' active low' : ' active') : '');
      box.textContent = formatClock(seconds);
    }
  }

  handleKey(key) {
    const s = this.state;
    if (!s || !s.steps || !s.steps.length) return false;
    const last = s.steps.length - 1;
    const current = this.viewIndex !== null ? this.viewIndex : last;
    if (key === 'left') {
      if (current > 0) { this.viewIndex = current - 1; this.showPosition(false); this.playSound(s.steps[this.viewIndex]); }
    } else if (key === 'right') {
      if (this.viewIndex !== null) {
        this.viewIndex = current + 1;
        this.playSound(s.steps[this.viewIndex]);
        if (this.viewIndex >= last) { this.viewIndex = null; this.liveIndex = last; }
        this.showPosition(true);
      }
    } else if (key === 'up') { this.viewIndex = 0; this.showPosition(false); }
    else if (key === 'down' || key === 'OK') {
      if (this.viewIndex !== null) { this.viewIndex = null; this.liveIndex = last; this.showPosition(false); }
    } else return false;
    return true;
  }

  showPosition(animate) {
    const s = this.state;
    let fen = s.fen, lastMove = s.lastMove;
    let index = this.viewIndex;
    if (index === null && this.liveIndex !== null && this.liveIndex < this.lastIndex()) index = this.liveIndex;
    if (index !== null) { const e = s.steps[index]; fen = e.fen; lastMove = e.uci; }
    this.board.draw({ fen, size: s.size, flipped: s.orientation === 'black', lastMove, id: s.id, animate, check: index === null ? s.check : '' });
    this.updateMoveInfo();
  }

  updateMoveInfo() {
    const steps = this.state.steps || [];
    if (!steps.length) { this.moveInfo.textContent = ''; this.hint.textContent = 'Voltar: escolher outra partida'; return; }
    const last = steps.length - 1, total = steps[last].ply;
    if (this.viewIndex === null) {
      this.moveInfo.className = 'abs moveinfo';
      const shown = this.liveIndex !== null && this.liveIndex < last ? this.liveIndex : last;
      this.moveInfo.textContent = total === 0 ? 'Nenhum lance ainda' : moveLabel(steps[shown]) + '   ·   último lance';
      this.hint.textContent = 'Esquerda: lances anteriores  ·  Cima: início  ·  Voltar: grade';
    } else {
      this.moveInfo.className = 'abs moveinfo history';
      const e = steps[this.viewIndex];
      this.moveInfo.textContent = e.ply === 0 ? 'Posição inicial   ·   ' + total + ' lances' : moveLabel(e) + '   ·   lance ' + e.ply + ' de ' + total;
      this.hint.textContent = 'Esquerda / direita: lances  ·  Baixo ou OK: ao vivo  ·  Voltar: grade';
    }
  }
}
