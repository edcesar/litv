// Motor de xadrez enxuto (mesmo do app da Roku): FEN, lances legais, UCI, SAN, mate.
// Casas 0..63, a1 = 0, h1 = 7, a8 = 56. Peças: "wp", "bn", "wk"... ou "".
'use strict';

const Chess = (() => {
  const START = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';
  const DIRS = {
    n: [[1, 2], [2, 1], [2, -1], [1, -2], [-1, -2], [-2, -1], [-2, 1], [-1, 2]],
    b: [[1, 1], [1, -1], [-1, 1], [-1, -1]],
    r: [[1, 0], [-1, 0], [0, 1], [0, -1]],
    k: [[1, 1], [1, -1], [-1, 1], [-1, -1], [1, 0], [-1, 0], [0, 1], [0, -1]],
  };
  DIRS.q = DIRS.k;

  const square = (name) => {
    if (!name || name.length < 2) return -1;
    const f = name.charCodeAt(0) - 97, r = parseInt(name[1], 10) - 1;
    return f < 0 || f > 7 || r < 0 || r > 7 ? -1 : r * 8 + f;
  };
  const squareName = (sq) => String.fromCharCode(97 + (sq % 8)) + (Math.floor(sq / 8) + 1);
  const other = (c) => (c === 'w' ? 'b' : 'w');

  function parse(fen) {
    const parts = fen.trim().split(/\s+/);
    const board = new Array(64).fill('');
    const rows = parts[0].split('/');
    for (let r = 0; r < 8; r++) {
      const rank = 7 - r;
      let file = 0;
      for (const c of rows[r] || '') {
        if (c >= '1' && c <= '8') file += parseInt(c, 10);
        else if (file < 8) { board[rank * 8 + file] = c === c.toUpperCase() ? 'w' + c.toLowerCase() : 'b' + c; file++; }
      }
    }
    return {
      board, turn: parts[1] || 'w',
      castling: parts[2] && parts[2] !== '-' ? parts[2] : '',
      ep: parts[3] && parts[3] !== '-' ? square(parts[3]) : -1,
      half: parseInt(parts[4] || '0', 10), full: parseInt(parts[5] || '1', 10),
    };
  }

  function toFen(ps) {
    const rows = [];
    for (let rank = 7; rank >= 0; rank--) {
      let row = '', empty = 0;
      for (let file = 0; file < 8; file++) {
        const p = ps.board[rank * 8 + file];
        if (!p) { empty++; continue; }
        if (empty) { row += empty; empty = 0; }
        row += p[0] === 'w' ? p[1].toUpperCase() : p[1];
      }
      if (empty) row += empty;
      rows.push(row);
    }
    return rows.join('/') + ' ' + ps.turn + ' ' + (ps.castling || '-') + ' ' + (ps.ep >= 0 ? squareName(ps.ep) : '-') + ' ' + ps.half + ' ' + ps.full;
  }

  const copy = (ps) => ({ board: ps.board.slice(), turn: ps.turn, castling: ps.castling, ep: ps.ep, half: ps.half, full: ps.full });

  function attacked(ps, sq, by) {
    const b = ps.board, f = sq % 8, r = Math.floor(sq / 8);
    const at = (ff, rr) => (ff >= 0 && ff < 8 && rr >= 0 && rr < 8 ? b[rr * 8 + ff] : null);
    const dr = by === 'b' ? 1 : -1;
    if (at(f - 1, r + dr) === by + 'p' || at(f + 1, r + dr) === by + 'p') return true;
    for (const [x, y] of DIRS.n) if (at(f + x, r + y) === by + 'n') return true;
    for (const [x, y] of DIRS.k) if (at(f + x, r + y) === by + 'k') return true;
    for (const [x, y] of DIRS.k) {
      const diagonal = x !== 0 && y !== 0;
      let ff = f + x, rr = r + y;
      while (ff >= 0 && ff < 8 && rr >= 0 && rr < 8) {
        const p = b[rr * 8 + ff];
        if (p) {
          if (p[0] === by) {
            const k = p[1];
            if (k === 'q' || (diagonal && k === 'b') || (!diagonal && k === 'r')) return true;
          }
          break;
        }
        ff += x; rr += y;
      }
    }
    return false;
  }

  const king = (ps, color) => ps.board.indexOf(color + 'k');
  function inCheck(ps) {
    const k = king(ps, ps.turn);
    return k >= 0 && attacked(ps, k, other(ps.turn));
  }

  function pseudoMoves(ps, from = -1) {
    const moves = [], color = ps.turn;
    const first = from >= 0 ? from : 0, last = from >= 0 ? from : 63;
    for (let sq = first; sq <= last; sq++) {
      const p = ps.board[sq];
      if (!p || p[0] !== color) continue;
      const kind = p[1], f = sq % 8, r = Math.floor(sq / 8);
      if (kind === 'p') { pawnMoves(ps, sq, color, moves); continue; }
      for (const [x, y] of DIRS[kind]) {
        let ff = f + x, rr = r + y;
        while (ff >= 0 && ff < 8 && rr >= 0 && rr < 8) {
          const t = ps.board[rr * 8 + ff];
          if (!t || t[0] !== color) moves.push({ from: sq, to: rr * 8 + ff, promo: '', castle: false });
          if (t || kind === 'n' || kind === 'k') break;
          ff += x; rr += y;
        }
      }
      if (kind === 'k') castleMoves(ps, sq, color, moves);
    }
    return moves;
  }

  function pawnMoves(ps, sq, color, moves) {
    const f = sq % 8, r = Math.floor(sq / 8);
    const dr = color === 'w' ? 1 : -1, startRank = color === 'w' ? 1 : 6, lastRank = color === 'w' ? 7 : 0;
    const rr = r + dr;
    if (rr < 0 || rr > 7) return;
    const targets = [];
    if (!ps.board[rr * 8 + f]) {
      targets.push(rr * 8 + f);
      const r2 = r + 2 * dr;
      if (r === startRank && !ps.board[r2 * 8 + f]) targets.push(r2 * 8 + f);
    }
    for (const df of [-1, 1]) {
      const ff = f + df;
      if (ff < 0 || ff > 7) continue;
      const t = ps.board[rr * 8 + ff];
      if ((t && t[0] !== color) || rr * 8 + ff === ps.ep) targets.push(rr * 8 + ff);
    }
    for (const t of targets) {
      if (Math.floor(t / 8) === lastRank) for (const promo of 'qrbn') moves.push({ from: sq, to: t, promo, castle: false });
      else moves.push({ from: sq, to: t, promo: '', castle: false });
    }
  }

  // Roque, também Chess960 (K/Q = torre mais externa; letras de coluna = Shredder-FEN)
  function castleMoves(ps, k, color, moves) {
    const rights = ps.castling;
    if (!rights) return;
    const rank = color === 'w' ? 0 : 7;
    if (Math.floor(k / 8) !== rank) return;
    const enemy = other(color);
    for (const side of ['k', 'q']) {
      const letter = color === 'w' ? side.toUpperCase() : side;
      let rook = -1;
      if (rights.includes(letter)) {
        if (side === 'k') { for (let f = 7; f > k % 8; f--) if (ps.board[rank * 8 + f] === color + 'r') { rook = rank * 8 + f; break; } }
        else { for (let f = 0; f < k % 8; f++) if (ps.board[rank * 8 + f] === color + 'r') { rook = rank * 8 + f; break; } }
      } else {
        for (const c of rights) {
          const isWhite = c === c.toUpperCase();
          if (isWhite !== (color === 'w')) continue;
          const f = c.toLowerCase().charCodeAt(0) - 97;
          if (f < 0 || f > 7 || 'kq'.includes(c.toLowerCase())) continue;
          if ((side === 'k' && f > k % 8) || (side === 'q' && f < k % 8)) if (ps.board[rank * 8 + f] === color + 'r') rook = rank * 8 + f;
        }
      }
      if (rook < 0) continue;
      const kingTo = rank * 8 + (side === 'k' ? 6 : 2), rookTo = rank * 8 + (side === 'k' ? 5 : 3);
      const lo = Math.min(k, kingTo, rook, rookTo), hi = Math.max(k, kingTo, rook, rookTo);
      let ok = true;
      for (let s = lo; s <= hi; s++) if (s !== k && s !== rook && ps.board[s]) ok = false;
      if (ok) {
        const dir = kingTo < k ? -1 : 1;
        for (let s = k; ; s += dir) {
          if (attacked(ps, s, enemy)) { ok = false; break; }
          if (s === kingTo) break;
        }
      }
      if (ok) moves.push({ from: k, to: kingTo, promo: '', castle: true, rook, rookTo });
    }
  }

  function legalMoves(ps, from = -1) {
    return pseudoMoves(ps, from).filter((mv) => {
      const n = apply(ps, mv);
      const k = king(n, ps.turn);
      return k < 0 || !attacked(n, k, n.turn);
    });
  }

  function apply(ps, mv) {
    const n = copy(ps), b = n.board, color = ps.turn;
    let piece = b[mv.from], captured = b[mv.to];
    const kind = piece[1];
    if (mv.castle) {
      b[mv.from] = ''; b[mv.rook] = ''; b[mv.to] = color + 'k'; b[mv.rookTo] = color + 'r'; captured = '';
    } else {
      b[mv.from] = '';
      if (kind === 'p' && mv.to === ps.ep && !captured && mv.to % 8 !== mv.from % 8) {
        b[Math.floor(mv.from / 8) * 8 + (mv.to % 8)] = ''; captured = 'p';
      }
      if (mv.promo) piece = color + mv.promo;
      b[mv.to] = piece;
    }
    let rights = n.castling;
    if (kind === 'k') rights = remove(rights, color === 'w' ? 'KQABCDEFGH' : 'kqabcdefgh');
    for (const s of [mv.from, mv.to]) if (Math.floor(s / 8) === 0 || Math.floor(s / 8) === 7) rights = rookRights(ps, rights, s);
    n.castling = rights;
    n.ep = kind === 'p' && Math.abs(mv.to - mv.from) === 16 ? (mv.from + mv.to) / 2 : -1;
    n.half = kind === 'p' || captured ? 0 : ps.half + 1;
    if (color === 'b') n.full = ps.full + 1;
    n.turn = other(color);
    n.captured = !!captured;
    return n;
  }

  const remove = (text, letters) => [...text].filter((c) => !letters.includes(c)).join('');

  function rookRights(ps, rights, s) {
    const p = ps.board[s];
    if (p !== 'wr' && p !== 'br') return rights;
    const color = p[0], rank = Math.floor(s / 8), k = king(ps, color);
    if (k < 0 || Math.floor(k / 8) !== rank) return rights;
    const side = s % 8 > k % 8 ? 'k' : 'q';
    let outer = true;
    if (side === 'k') { for (let f = s % 8 + 1; f < 8; f++) if (ps.board[rank * 8 + f] === color + 'r') outer = false; }
    else { for (let f = 0; f < s % 8; f++) if (ps.board[rank * 8 + f] === color + 'r') outer = false; }
    let letters = String.fromCharCode(97 + (s % 8)) + (outer ? side : '');
    if (color === 'w') letters = letters.toUpperCase();
    return remove(rights, letters);
  }

  function uciMove(ps, uci) {
    const from = square(uci.slice(0, 2)), dest = square(uci.slice(2, 4));
    const promo = uci.length > 4 ? uci[4].toLowerCase() : '';
    for (const mv of legalMoves(ps, from)) {
      if (mv.promo === promo || (!promo && mv.promo === 'q')) {
        if (mv.to === dest || (mv.castle && mv.rook === dest)) return mv;
      }
    }
    return null;
  }

  const moveUci = (mv) => squareName(mv.from) + squareName(mv.to) + mv.promo;

  function sanMove(ps, san) {
    let s = san.replace(/[+#!?]/g, '').trim();
    if (!s) return null;
    if (/^(O-O(-O)?|0-0(-0)?)$/.test(s)) {
      const long = s.length === 5;
      for (const mv of legalMoves(ps, king(ps, ps.turn))) {
        if (mv.castle && ((long && mv.to % 8 === 2) || (!long && mv.to % 8 === 6))) return mv;
      }
      return null;
    }
    let promo = '';
    const eq = s.indexOf('=');
    if (eq >= 0) { promo = (s[eq + 1] || '').toLowerCase(); s = s.slice(0, eq); }
    else if (s.length > 2 && 'QRBN'.includes(s[s.length - 1]) && s[0] >= 'a' && s[0] <= 'h') { promo = s[s.length - 1].toLowerCase(); s = s.slice(0, -1); }
    let kind = 'p';
    if ('KQRBN'.includes(s[0])) { kind = s[0].toLowerCase(); s = s.slice(1); }
    s = s.replace(/[x-]/g, '');
    if (s.length < 2) return null;
    const dest = square(s.slice(-2));
    const hint = s.slice(0, -2);
    let hintFile = -1, hintRank = -1;
    for (const c of hint) {
      if (c >= 'a' && c <= 'h') hintFile = c.charCodeAt(0) - 97;
      if (c >= '1' && c <= '8') hintRank = parseInt(c, 10) - 1;
    }
    const candidates = [];
    for (let sq = 0; sq < 64; sq++) {
      if (ps.board[sq] !== ps.turn + kind) continue;
      if ((hintFile >= 0 && sq % 8 !== hintFile) || (hintRank >= 0 && Math.floor(sq / 8) !== hintRank)) continue;
      for (const mv of pseudoMoves(ps, sq)) if (mv.to === dest && !mv.castle && mv.promo === promo) candidates.push(mv);
    }
    if (candidates.length === 1) return candidates[0];
    for (const mv of candidates) {
      const n = apply(ps, mv), k = king(n, ps.turn);
      if (k < 0 || !attacked(n, k, n.turn)) return mv;
    }
    return null;
  }

  function moveSan(ps, mv) {
    let san;
    if (mv.castle) san = mv.to % 8 === 2 ? 'O-O-O' : 'O-O';
    else {
      const piece = ps.board[mv.from], kind = piece[1];
      const capture = !!ps.board[mv.to] || (kind === 'p' && mv.to === ps.ep && mv.to % 8 !== mv.from % 8);
      const dest = squareName(mv.to);
      if (kind === 'p') {
        san = (capture ? squareName(mv.from)[0] + 'x' : '') + dest + (mv.promo ? '=' + mv.promo.toUpperCase() : '');
      } else {
        let sameFile = false, sameRank = false, others = false;
        for (let sq = 0; sq < 64; sq++) {
          if (sq === mv.from || ps.board[sq] !== piece) continue;
          if (legalMoves(ps, sq).some((o) => o.to === mv.to)) {
            others = true;
            if (sq % 8 === mv.from % 8) sameFile = true;
            if (Math.floor(sq / 8) === Math.floor(mv.from / 8)) sameRank = true;
          }
        }
        const from = squareName(mv.from);
        let hint = '';
        if (others) hint = !sameFile ? from[0] : !sameRank ? from[1] : from;
        san = kind.toUpperCase() + hint + (capture ? 'x' : '') + dest;
      }
    }
    const n = apply(ps, mv);
    if (inCheck(n)) san += legalMoves(n).length === 0 ? '#' : '+';
    return san;
  }

  const isMate = (ps) => inCheck(ps) && legalMoves(ps).length === 0;

  // Lista SAN -> [{ ply, san, uci, fen, capture }], começando pela posição inicial
  function replay(startFen, sans) {
    let ps = parse(startFen);
    const steps = [{ ply: 0, san: '', uci: '', fen: toFen(ps), capture: false }];
    let ply = 0;
    for (const san of sans) {
      if (!san) continue;
      const mv = sanMove(ps, san);
      if (!mv) break;
      ps = apply(ps, mv);
      steps.push({ ply: ++ply, san, uci: moveUci(mv), fen: toFen(ps), capture: ps.captured });
    }
    return steps;
  }

  const turnOf = (fen) => (fen.split(' ')[1] === 'b' ? 'black' : 'white');
  const checkSquare = (ps) => (inCheck(ps) ? squareName(king(ps, ps.turn)) : '');

  return { START, parse, toFen, square, squareName, legalMoves, apply, uciMove, moveUci, sanMove, moveSan, isMate, inCheck, replay, turnOf, checkSquare, king };
})();

if (typeof module !== 'undefined') module.exports = Chess;
