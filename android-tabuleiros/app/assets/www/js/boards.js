// Tabuleiros de damas e de xadrez desenhados a partir de uma FEN, com destaque
// do último lance, animação da peça, setas/círculos (estudos) e cursor (problemas).
'use strict';

// ---------- Damas ----------

// FEN "W:W31,K45:B1-20:H0:F1" -> lista indexada pela casa com "w", "b", "wk", "bk" ou ""
function parseDraughtsFen(fen, squares) {
  const pieces = new Array(squares + 1).fill('');
  const parts = fen.split(':');
  for (let i = 1; i < parts.length; i++) {
    const part = parts[i];
    const side = part[0] ? part[0].toLowerCase() : '';
    if (side !== 'w' && side !== 'b') continue;
    for (let token of part.slice(1).split(',')) {
      let suffix = '';
      if (token[0] === 'K') { suffix = 'k'; token = token.slice(1); }
      // G (fantasma) e P (dama capturada pendente) não aparecem
      if (!/^\d/.test(token)) continue;
      const [a, b] = token.split('-');
      const first = parseInt(a, 10);
      const last = b ? parseInt(b, 10) : first;
      for (let sq = first; sq <= last; sq++) if (sq >= 1 && sq <= squares) pieces[sq] = side + suffix;
    }
  }
  return pieces;
}

// Linha e coluna da casa escura (casa 1 no alto, lado das pretas)
function draughtsRowCol(sq, n, flipped) {
  const perRow = n / 2;
  let row = Math.floor((sq - 1) / perRow);
  let col = ((sq - 1) % perRow) * 2 + (row % 2 === 0 ? 1 : 0);
  if (flipped) { row = n - 1 - row; col = n - 1 - col; }
  return [row, col];
}

function draughtsSquareAt(row, col, n) {
  if (row < 0 || col < 0 || row >= n || col >= n || (row + col) % 2 === 0) return 0;
  return row * (n / 2) + Math.floor(col / 2) + 1;
}

// "0308" -> [3, 8]
function moveSquares(uci) {
  const list = [];
  for (let i = 0; i + 1 < (uci || '').length; i += 2) list.push(parseInt(uci.substr(i, 2), 10));
  return list;
}

function draughtsTurn(fen) { return (fen[0] || '').toUpperCase() === 'B' ? 'black' : 'white'; }

// ---------- Tabuleiro genérico ----------

class Board {
  // kind: "draughts" ou "chess"
  constructor(kind, size) {
    this.kind = kind;
    this.size = size;
    this.root = el('div', { class: 'board' });
    this.root.style.width = this.root.style.height = size + 'px';
    this.bg = el('img', { class: 'board-bg' });
    this.marks = el('div', { class: 'layer' });
    this.piecesLayer = el('div', { class: 'layer' });
    this.overlay = el('div', { class: 'layer' });
    this.root.append(this.bg, this.marks, this.piecesLayer, this.overlay);
    this.pool = [];
    this.prev = { id: '', fen: '' };
    this.n = kind === 'chess' ? 8 : 10;
  }

  get cell() { return this.size / this.n; }

  // Casa -> [linha, coluna] na tela
  cellOf(square, flipped) {
    if (this.kind === 'chess') {
      if (typeof square !== 'string' || square.length < 2) return null;
      let col = square.charCodeAt(0) - 97;
      let row = 8 - parseInt(square[1], 10);
      if (col < 0 || col > 7 || row < 0 || row > 7) return null;
      if (flipped) { row = 7 - row; col = 7 - col; }
      return [row, col];
    }
    return draughtsRowCol(square, this.n, flipped);
  }

  // p = { fen, size (damas), flipped, lastMove, id, animate, check }
  draw(p) {
    if (!p || !p.fen) return;
    this.pos = p;
    const flipped = !!p.flipped;
    if (this.kind === 'draughts') this.n = p.size === 8 ? 8 : 10;
    const cell = this.cell;
    this.bg.src = this.kind === 'chess' ? 'img/chess_board.png' : 'img/board_' + this.n + '.png';

    // Último lance e xeque
    this.marks.textContent = '';
    const lastMove = p.lastMove || '';
    const marked = this.kind === 'chess'
      ? (lastMove.length >= 4 ? [lastMove.slice(0, 2), lastMove.slice(2, 4)] : [])
      : moveSquares(lastMove);
    for (const s of marked) this.mark(this.cellOf(s, flipped), this.kind === 'chess' ? 'rgba(155,199,0,0.41)' : '#9aa33c');
    if (p.check) this.mark(this.cellOf(p.check, flipped), 'radial-gradient(circle, rgba(255,0,0,0.9) 0%, rgba(231,0,0,0.6) 30%, rgba(169,0,0,0) 70%)');

    // Peças
    const pieces = this.kind === 'chess' ? chessPiecesFromFen(p.fen) : this.draughtsPieces(p.fen);
    let used = 0;
    const byCell = {};
    const inset = this.kind === 'chess' ? 0 : cell * 0.07;
    for (const [square, piece] of pieces) {
      const rc = this.cellOf(square, flipped);
      if (!rc) continue;
      let img = this.pool[used];
      if (!img) { img = el('img', { class: 'piece' }); this.pool.push(img); this.piecesLayer.appendChild(img); }
      const src = this.kind === 'chess' ? 'img/chess/' + piece + '.png' : 'img/piece_' + piece + '.png';
      if (img.dataset.src !== src) { img.src = src; img.dataset.src = src; }
      img.style.width = img.style.height = (cell - inset * 2) + 'px';
      img.style.transition = 'none';
      img.style.transform = `translate(${rc[1] * cell + inset}px, ${rc[0] * cell + inset}px)`;
      img.style.display = '';
      byCell[rc[0] + ',' + rc[1]] = img;
      used++;
    }
    for (let i = used; i < this.pool.length; i++) this.pool[i].style.display = 'none';

    // Desliza a peça do lance novo (mesma partida e posição mudou)
    const id = p.id || '';
    if (p.animate && id && id === this.prev.id && p.fen !== this.prev.fen && marked.length >= 2) {
      const from = this.cellOf(marked[0], flipped);
      const to = this.cellOf(marked[marked.length - 1], flipped);
      const img = to && byCell[to[0] + ',' + to[1]];
      if (from && img) {
        const target = img.style.transform;
        img.style.transform = `translate(${from[1] * cell + inset}px, ${from[0] * cell + inset}px)`;
        void img.offsetWidth; // aplica a posição inicial antes da transição
        img.style.transition = 'transform 220ms ease-out';
        img.style.transform = target;
      }
    }
    this.prev = { id, fen: p.fen };
  }

  draughtsPieces(fen) {
    const squares = this.n * this.n / 2;
    const list = [];
    parseDraughtsFen(fen, squares).forEach((piece, sq) => { if (piece) list.push([sq, piece]); });
    return list;
  }

  mark(rc, color) {
    if (!rc) return;
    const d = el('div', { class: 'mark' });
    const cell = this.cell;
    Object.assign(d.style, { width: cell + 'px', height: cell + 'px', transform: `translate(${rc[1] * cell}px, ${rc[0] * cell}px)`, background: color });
    this.marks.appendChild(d);
  }

  // ---------- Camada de cima: cursor, seleção, destinos, setas ----------

  clearOverlay() { this.overlay.textContent = ''; }

  overlayCell(rc, cls) {
    if (!rc) return null;
    const d = el('div', { class: cls });
    const cell = this.cell;
    Object.assign(d.style, { width: cell + 'px', height: cell + 'px', transform: `translate(${rc[1] * cell}px, ${rc[0] * cell}px)` });
    this.overlay.appendChild(d);
    return d;
  }

  // Setas e círculos dos estudos: [{ brush, orig, dest }]
  drawShapes(shapes, flipped) {
    if (!shapes || !shapes.length) return;
    const colors = { green: '#15781B', red: '#882020', blue: '#003088', yellow: '#e68f00', G: '#15781B', R: '#882020', B: '#003088', Y: '#e68f00' };
    const ns = 'http://www.w3.org/2000/svg';
    const svg = document.createElementNS(ns, 'svg');
    svg.setAttribute('width', this.size);
    svg.setAttribute('height', this.size);
    svg.classList.add('shapes');
    const cell = this.cell;
    const center = (s) => {
      const rc = this.cellOf(this.kind === 'chess' ? s : parseInt(s, 10), flipped);
      return rc ? [(rc[1] + 0.5) * cell, (rc[0] + 0.5) * cell] : null;
    };
    let markerId = 0;
    for (const sh of shapes) {
      const color = colors[sh.brush] || colors.green;
      const a = center(sh.orig);
      if (!a) continue;
      if (!sh.dest || sh.dest === sh.orig) {
        const c = document.createElementNS(ns, 'circle');
        c.setAttribute('cx', a[0]); c.setAttribute('cy', a[1]); c.setAttribute('r', cell * 0.44);
        c.setAttribute('fill', 'none'); c.setAttribute('stroke', color); c.setAttribute('stroke-width', cell * 0.08);
        c.setAttribute('opacity', '0.8');
        svg.appendChild(c);
        continue;
      }
      const b = center(sh.dest);
      if (!b) continue;
      const id = 'ah' + (++markerId) + Math.random().toString(36).slice(2, 6);
      const marker = document.createElementNS(ns, 'marker');
      marker.setAttribute('id', id); marker.setAttribute('orient', 'auto');
      marker.setAttribute('markerWidth', '4'); marker.setAttribute('markerHeight', '8');
      marker.setAttribute('refX', '2.05'); marker.setAttribute('refY', '2.01');
      const path = document.createElementNS(ns, 'path');
      path.setAttribute('d', 'M0,0 V4 L3,2 Z'); path.setAttribute('fill', color);
      marker.appendChild(path);
      svg.appendChild(marker);
      const dx = b[0] - a[0], dy = b[1] - a[1], len = Math.hypot(dx, dy);
      const shorten = cell * 0.25;
      const line = document.createElementNS(ns, 'line');
      line.setAttribute('x1', a[0]); line.setAttribute('y1', a[1]);
      line.setAttribute('x2', b[0] - dx / len * shorten); line.setAttribute('y2', b[1] - dy / len * shorten);
      line.setAttribute('stroke', color); line.setAttribute('stroke-width', cell * 0.16);
      line.setAttribute('stroke-linecap', 'round'); line.setAttribute('marker-end', `url(#${id})`);
      line.setAttribute('opacity', '0.8');
      svg.appendChild(line);
    }
    this.overlay.appendChild(svg);
  }
}

// Peças de uma FEN de xadrez: [["e4", "wp"], ...]
function chessPiecesFromFen(fen) {
  const rows = fen.split(' ')[0].split('/');
  const list = [];
  for (let r = 0; r < 8; r++) {
    let file = 0;
    for (const c of rows[r] || '') {
      if (c >= '1' && c <= '8') { file += parseInt(c, 10); continue; }
      if (file > 7) break;
      const color = c === c.toUpperCase() ? 'w' : 'b';
      list.push([String.fromCharCode(97 + file) + (8 - r), color + c.toLowerCase()]);
      file++;
    }
  }
  return list;
}
