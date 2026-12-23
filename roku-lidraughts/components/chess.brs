' Motor de xadrez enxuto: lê FEN, gera lances legais, aplica lances em UCI ou SAN.
' Casas: índice 0..63, a1 = 0, h1 = 7, a8 = 56. Peças: "wp", "bn", "wk"... ou "".
' Usado no histórico das partidas, nos estudos (PGN) e na validação dos problemas.

function chessParseFen(fen as string) as object
    parts = fen.Trim().Split(" ")
    board = []
    for i = 0 to 63
        board.Push("")
    end for
    rows = parts[0].Split("/")
    for r = 0 to 7
        rank = 7 - r
        file = 0
        row = ""
        if r < rows.Count() then row = rows[r]
        for i = 0 to Len(row) - 1
            c = Mid(row, i + 1, 1)
            if c >= "1" and c <= "8" then
                file = file + Int(Val(c))
            else if file < 8 then
                if UCase(c) = c then
                    board[rank * 8 + file] = "w" + LCase(c)
                else
                    board[rank * 8 + file] = "b" + c
                end if
                file = file + 1
            end if
        end for
    end for
    ps = { board: board, turn: "w", castling: "", ep: -1, half: 0, full: 1 }
    if parts.Count() > 1 then ps.turn = parts[1]
    if parts.Count() > 2 and parts[2] <> "-" then ps.castling = parts[2]
    if parts.Count() > 3 and parts[3] <> "-" then ps.ep = chessSquare(parts[3])
    if parts.Count() > 4 then ps.half = Int(Val(parts[4]))
    if parts.Count() > 5 then ps.full = Int(Val(parts[5]))
    return ps
end function

function chessToFen(ps as object) as string
    rows = []
    for rank = 7 to 0 step -1
        row = ""
        empty = 0
        for file = 0 to 7
            p = ps.board[rank * 8 + file]
            if p = "" then
                empty = empty + 1
            else
                if empty > 0 then row = row + empty.ToStr()
                empty = 0
                letter = tail(p, 1)
                if Left(p, 1) = "w" then letter = UCase(letter)
                row = row + letter
            end if
        end for
        if empty > 0 then row = row + empty.ToStr()
        rows.Push(row)
    end for
    castling = ps.castling
    if castling = "" then castling = "-"
    ep = "-"
    if ps.ep >= 0 then ep = chessSquareName(ps.ep)
    return rows.Join("/") + " " + ps.turn + " " + castling + " " + ep + " " + ps.half.ToStr() + " " + ps.full.ToStr()
end function

function chessSquare(name as string) as integer
    if Len(name) < 2 then return -1
    file = Asc(LCase(Left(name, 1))) - Asc("a")
    rank = Int(Val(Mid(name, 2, 1))) - 1
    if file < 0 or file > 7 or rank < 0 or rank > 7 then return -1
    return rank * 8 + file
end function

function chessSquareName(sq as integer) as string
    return Chr(Asc("a") + (sq mod 8)) + ((sq \ 8) + 1).ToStr()
end function

function chessCopy(ps as object) as object
    board = []
    board.Append(ps.board)
    return { board: board, turn: ps.turn, castling: ps.castling, ep: ps.ep, half: ps.half, full: ps.full }
end function

' ---------- Ataques e lances ----------

function chessDirs(kind as string) as object
    if kind = "n" then return [[1, 2], [2, 1], [2, -1], [1, -2], [-1, -2], [-2, -1], [-2, 1], [-1, 2]]
    if kind = "b" then return [[1, 1], [1, -1], [-1, 1], [-1, -1]]
    if kind = "r" then return [[1, 0], [-1, 0], [0, 1], [0, -1]]
    return [[1, 1], [1, -1], [-1, 1], [-1, -1], [1, 0], [-1, 0], [0, 1], [0, -1]]
end function

' A casa sq é atacada por alguma peça da cor "by"?
function chessAttacked(ps as object, sq as integer, by as string) as boolean
    b = ps.board
    f = sq mod 8
    r = sq \ 8
    ' peões
    dr = -1
    if by = "b" then dr = 1
    for each df in [-1, 1]
        ff = f + df
        rr = r + dr
        if ff >= 0 and ff < 8 and rr >= 0 and rr < 8 then
            if b[rr * 8 + ff] = by + "p" then return true
        end if
    end for
    ' cavalos e rei
    for each d in chessDirs("n")
        ff = f + d[0]
        rr = r + d[1]
        if ff >= 0 and ff < 8 and rr >= 0 and rr < 8 then
            if b[rr * 8 + ff] = by + "n" then return true
        end if
    end for
    for each d in chessDirs("k")
        ff = f + d[0]
        rr = r + d[1]
        if ff >= 0 and ff < 8 and rr >= 0 and rr < 8 then
            if b[rr * 8 + ff] = by + "k" then return true
        end if
    end for
    ' peças de longo alcance
    for each d in chessDirs("k")
        diagonal = d[0] <> 0 and d[1] <> 0
        ff = f + d[0]
        rr = r + d[1]
        while ff >= 0 and ff < 8 and rr >= 0 and rr < 8
            p = b[rr * 8 + ff]
            if p <> "" then
                if Left(p, 1) = by then
                    kind = tail(p, 1)
                    if kind = "q" then return true
                    if diagonal and kind = "b" then return true
                    if not diagonal and kind = "r" then return true
                end if
                exit while
            end if
            ff = ff + d[0]
            rr = rr + d[1]
        end while
    end for
    return false
end function

function chessKing(ps as object, color as string) as integer
    for i = 0 to 63
        if ps.board[i] = color + "k" then return i
    end for
    return -1
end function

function chessInCheck(ps as object) as boolean
    k = chessKing(ps, ps.turn)
    if k < 0 then return false
    return chessAttacked(ps, k, chessOther(ps.turn))
end function

function chessOther(color as string) as string
    if color = "w" then return "b"
    return "w"
end function

' Lances pseudo-legais da peça em "from" (from = -1: todas as peças do lado a jogar)
function chessPseudoMoves(ps as object, from as integer) as object
    moves = []
    color = ps.turn
    first = 0
    last = 63
    if from >= 0 then
        first = from
        last = from
    end if
    for sq = first to last
        p = ps.board[sq]
        if p <> "" and Left(p, 1) = color then
            kind = tail(p, 1)
            f = sq mod 8
            r = sq \ 8
            if kind = "p" then
                chessPawnMoves(ps, sq, color, moves)
            else if kind = "n" or kind = "k" then
                for each d in chessDirs(kind)
                    ff = f + d[0]
                    rr = r + d[1]
                    if ff >= 0 and ff < 8 and rr >= 0 and rr < 8 then
                        t = ps.board[rr * 8 + ff]
                        if t = "" or Left(t, 1) <> color then moves.Push({ from: sq, to: rr * 8 + ff, promo: "", castle: false })
                    end if
                end for
                if kind = "k" then chessCastleMoves(ps, sq, color, moves)
            else
                for each d in chessDirs(kind)
                    ff = f + d[0]
                    rr = r + d[1]
                    while ff >= 0 and ff < 8 and rr >= 0 and rr < 8
                        t = ps.board[rr * 8 + ff]
                        if t = "" then
                            moves.Push({ from: sq, to: rr * 8 + ff, promo: "", castle: false })
                        else
                            if Left(t, 1) <> color then moves.Push({ from: sq, to: rr * 8 + ff, promo: "", castle: false })
                            exit while
                        end if
                        ff = ff + d[0]
                        rr = rr + d[1]
                    end while
                end for
            end if
        end if
    end for
    return moves
end function

sub chessPawnMoves(ps as object, sq as integer, color as string, moves as object)
    f = sq mod 8
    r = sq \ 8
    dr = 1
    startRank = 1
    lastRank = 7
    if color = "b" then
        dr = -1
        startRank = 6
        lastRank = 0
    end if
    rr = r + dr
    if rr < 0 or rr > 7 then return
    targets = []
    if ps.board[rr * 8 + f] = "" then
        targets.Push(rr * 8 + f)
        r2 = r + 2 * dr
        if r = startRank and ps.board[r2 * 8 + f] = "" then targets.Push(r2 * 8 + f)
    end if
    for each df in [-1, 1]
        ff = f + df
        if ff >= 0 and ff < 8 then
            t = ps.board[rr * 8 + ff]
            if (t <> "" and Left(t, 1) <> color) or rr * 8 + ff = ps.ep then targets.Push(rr * 8 + ff)
        end if
    end for
    for each t in targets
        if t \ 8 = lastRank then
            for each promo in ["q", "r", "b", "n"]
                moves.Push({ from: sq, to: t, promo: promo, castle: false })
            end for
        else
            moves.Push({ from: sq, to: t, promo: "", castle: false })
        end if
    end for
end sub

' Roque (também Chess960): o rei vai para g/c e a torre para f/d.
' K/Q = torre mais externa do lado; letras de coluna (A-H / a-h) indicam a torre.
sub chessCastleMoves(ps as object, k as integer, color as string, moves as object)
    rights = ps.castling
    if rights = "" then return
    rank = 0
    if color = "b" then rank = 7
    if k \ 8 <> rank then return
    enemy = chessOther(color)
    for each side in ["k", "q"]
        letter = side
        if color = "w" then letter = UCase(side)
        rook = -1
        if rights.Instr(letter) >= 0 then
            ' torre mais externa do lado
            if side = "k" then
                for file = 7 to (k mod 8) + 1 step -1
                    if ps.board[rank * 8 + file] = color + "r" then
                        rook = rank * 8 + file
                        exit for
                    end if
                end for
            else
                for file = 0 to (k mod 8) - 1
                    if ps.board[rank * 8 + file] = color + "r" then
                        rook = rank * 8 + file
                        exit for
                    end if
                end for
            end if
        else
            ' Shredder-FEN: letra da coluna da torre
            for i = 0 to Len(rights) - 1
                c = Mid(rights, i + 1, 1)
                isWhite = UCase(c) = c
                if (isWhite and color = "w") or (not isWhite and color = "b") then
                    file = Asc(LCase(c)) - Asc("a")
                    if file >= 0 and file < 8 then
                        if (side = "k" and file > k mod 8) or (side = "q" and file < k mod 8) then
                            if ps.board[rank * 8 + file] = color + "r" then rook = rank * 8 + file
                        end if
                    end if
                end if
            end for
        end if
        if rook >= 0 then
            kingTo = rank * 8 + 6
            rookTo = rank * 8 + 5
            if side = "q" then
                kingTo = rank * 8 + 2
                rookTo = rank * 8 + 3
            end if
            ' casas no caminho do rei e da torre livres (fora o próprio rei e a torre)
            ok = true
            lo = k
            hi = k
            for each s in [kingTo, rook, rookTo]
                if s < lo then lo = s
                if s > hi then hi = s
            end for
            for s = lo to hi
                if s <> k and s <> rook and ps.board[s] <> "" then ok = false
            end for
            ' o rei não pode estar, passar nem chegar em casa atacada
            if ok then
                dir = 1
                if kingTo < k then dir = -1
                s = k
                while true
                    if chessAttacked(ps, s, enemy) then
                        ok = false
                        exit while
                    end if
                    if s = kingTo then exit while
                    s = s + dir
                end while
            end if
            if ok then moves.Push({ from: k, to: kingTo, promo: "", castle: true, rook: rook, rookTo: rookTo })
        end if
    end for
end sub

function chessLegalMoves(ps as object, from as integer) as object
    legal = []
    for each mv in chessPseudoMoves(ps, from)
        nextPos = chessApply(ps, mv)
        k = chessKing(nextPos, ps.turn)
        if k < 0 or not chessAttacked(nextPos, k, nextPos.turn) then legal.Push(mv)
    end for
    return legal
end function

' Aplica um lance { from, to, promo, castle, rook, rookTo } e devolve a nova posição
function chessApply(ps as object, mv as object) as object
    n = chessCopy(ps)
    b = n.board
    color = ps.turn
    piece = b[mv.from]
    captured = b[mv.to]
    kind = tail(piece, 1)

    if mv.castle = true then
        b[mv.from] = ""
        b[mv.rook] = ""
        b[mv.to] = color + "k"
        b[mv.rookTo] = color + "r"
        captured = ""
    else
        b[mv.from] = ""
        if kind = "p" and mv.to = ps.ep and captured = "" and (mv.to mod 8) <> (mv.from mod 8) then
            ' en passant
            b[(mv.from \ 8) * 8 + (mv.to mod 8)] = ""
            captured = "p"
        end if
        if mv.promo <> invalid and mv.promo <> "" then piece = color + mv.promo
        b[mv.to] = piece
    end if

    ' direitos de roque
    rights = n.castling
    if kind = "k" then
        if color = "w" then
            rights = chessRemove(rights, "KQABCDEFGH")
        else
            rights = chessRemove(rights, "kqabcdefgh")
        end if
    end if
    for each s in [mv.from, mv.to]
        if s = 0 or s = 7 or s = 56 or s = 63 or s \ 8 = 0 or s \ 8 = 7 then rights = chessRookRights(ps, rights, s)
    end for
    n.castling = rights

    n.ep = -1
    if kind = "p" and Abs(mv.to - mv.from) = 16 then n.ep = (mv.from + mv.to) \ 2
    if kind = "p" or captured <> "" then n.half = 0 else n.half = ps.half + 1
    if color = "b" then n.full = ps.full + 1
    n.turn = chessOther(color)
    n.captured = captured <> ""
    return n
end function

function chessRemove(text as string, letters as string) as string
    out = ""
    for i = 0 to Len(text) - 1
        c = Mid(text, i + 1, 1)
        if letters.Instr(c) < 0 then out = out + c
    end for
    return out
end function

' Torre que sai ou é capturada na casa s perde o direito de roque correspondente
function chessRookRights(ps as object, rights as string, s as integer) as string
    p = ps.board[s]
    if p <> "wr" and p <> "br" then return rights
    color = Left(p, 1)
    rank = s \ 8
    k = chessKing(ps, color)
    if k < 0 or k \ 8 <> rank then return rights
    fileLetter = Chr(Asc("a") + (s mod 8))
    side = "q"
    if s mod 8 > k mod 8 then side = "k"
    ' é a torre mais externa do lado?
    outer = true
    if side = "k" then
        for f = (s mod 8) + 1 to 7
            if ps.board[rank * 8 + f] = color + "r" then outer = false
        end for
    else
        for f = 0 to (s mod 8) - 1
            if ps.board[rank * 8 + f] = color + "r" then outer = false
        end for
    end if
    letters = fileLetter
    if outer then letters = letters + side
    if color = "w" then letters = UCase(letters)
    return chessRemove(rights, letters)
end function

' ---------- UCI e SAN ----------

' "e2e4", "e7e8q", roque como "e1g1" ou "e1h1" (rei na torre)
function chessUciMove(ps as object, uci as string) as dynamic
    from = chessSquare(Left(uci, 2))
    dest = chessSquare(Mid(uci, 3, 2))
    promo = ""
    if Len(uci) > 4 then promo = LCase(Mid(uci, 5, 1))
    for each mv in chessLegalMoves(ps, from)
        if mv.promo = promo or (promo = "" and mv.promo = "q") then
            if mv.to = dest then return mv
            if mv.castle = true and mv.rook = dest then return mv
        end if
    end for
    return invalid
end function

function chessMoveUci(mv as object) as string
    return chessSquareName(mv.from) + chessSquareName(mv.to) + mv.promo
end function

function chessSanMove(ps as object, san as string) as dynamic
    s = san
    for each c in ["+", "#", "!", "?"]
        s = s.Replace(c, "")
    end for
    s = s.Trim()
    if s = "" then return invalid
    if s = "O-O" or s = "0-0" or s = "O-O-O" or s = "0-0-0" then
        long = Len(s) = 5
        k = chessKing(ps, ps.turn)
        for each mv in chessLegalMoves(ps, k)
            if mv.castle = true then
                if (long and mv.to mod 8 = 2) or (not long and mv.to mod 8 = 6) then return mv
            end if
        end for
        return invalid
    end if

    promo = ""
    eq = s.Instr("=")
    if eq >= 0 then
        promo = LCase(Mid(s, eq + 2, 1))
        s = Left(s, eq)
    else if Len(s) > 2 and Instr(1, "QRBN", tail(s, 1)) > 0 and Left(s, 1) >= "a" and Left(s, 1) <= "h" then
        promo = LCase(tail(s, 1))
        s = Left(s, Len(s) - 1)
    end if

    kind = "p"
    first = Left(s, 1)
    if Instr(1, "KQRBN", first) > 0 then
        kind = LCase(first)
        s = Mid(s, 2)
    end if
    s = s.Replace("x", "").Replace("-", "")
    if Len(s) < 2 then return invalid
    dest = chessSquare(tail(s, 2))
    hint = Left(s, Len(s) - 2)
    hintFile = -1
    hintRank = -1
    for i = 0 to Len(hint) - 1
        c = Mid(hint, i + 1, 1)
        if c >= "a" and c <= "h" then hintFile = Asc(c) - Asc("a")
        if c >= "1" and c <= "8" then hintRank = Int(Val(c)) - 1
    end for

    candidates = []
    for sq = 0 to 63
        if ps.board[sq] = ps.turn + kind then
            if (hintFile < 0 or sq mod 8 = hintFile) and (hintRank < 0 or sq \ 8 = hintRank) then
                for each mv in chessPseudoMoves(ps, sq)
                    if mv.to = dest and mv.castle <> true and mv.promo = promo then candidates.Push(mv)
                end for
            end if
        end if
    end for
    if candidates.Count() = 1 then return candidates[0]
    for each mv in candidates
        nextPos = chessApply(ps, mv)
        k = chessKing(nextPos, ps.turn)
        if k < 0 or not chessAttacked(nextPos, k, nextPos.turn) then return mv
    end for
    return invalid
end function

' Notação SAN de um lance legal: "Nbd7", "exd5", "e8=Q+", "O-O#"
function chessMoveSan(ps as object, mv as object) as string
    if mv.castle = true then
        san = "O-O"
        if mv.to mod 8 = 2 then san = "O-O-O"
    else
        piece = ps.board[mv.from]
        kind = tail(piece, 1)
        capture = ps.board[mv.to] <> "" or (kind = "p" and mv.to = ps.ep and (mv.to mod 8) <> (mv.from mod 8))
        dest = chessSquareName(mv.to)
        if kind = "p" then
            san = ""
            if capture then san = Left(chessSquareName(mv.from), 1) + "x"
            san = san + dest
            if mv.promo <> "" then san = san + "=" + UCase(mv.promo)
        else
            ' outras peças iguais que também chegam na casa
            sameFile = false
            sameRank = false
            other = false
            for sq = 0 to 63
                if sq <> mv.from and ps.board[sq] = piece then
                    for each o in chessLegalMoves(ps, sq)
                        if o.to = mv.to then
                            other = true
                            if sq mod 8 = mv.from mod 8 then sameFile = true
                            if sq \ 8 = mv.from \ 8 then sameRank = true
                        end if
                    end for
                end if
            end for
            hint = ""
            from = chessSquareName(mv.from)
            if other then
                if not sameFile then
                    hint = Left(from, 1)
                else if not sameRank then
                    hint = Mid(from, 2, 1)
                else
                    hint = from
                end if
            end if
            san = UCase(kind) + hint
            if capture then san = san + "x"
            san = san + dest
        end if
    end if
    nextPs = chessApply(ps, mv)
    if chessInCheck(nextPs) then
        if chessLegalMoves(nextPs, -1).Count() = 0 then san = san + "#" else san = san + "+"
    end if
    return san
end function

' Xeque-mate na posição (lado a jogar sem lances e em xeque)
function chessIsMate(ps as object) as boolean
    if not chessInCheck(ps) then return false
    return chessLegalMoves(ps, -1).Count() = 0
end function

' Lista de lances SAN ("e4 e5 Nf3 ...") -> [{ ply, san, uci, fen }], começando pela posição inicial
function chessReplay(startFen as string, sanList as object) as object
    ps = chessParseFen(startFen)
    steps = [{ ply: 0, san: "", uci: "", fen: chessToFen(ps), capture: false }]
    ply = 0
    for each san in sanList
        mv = chessSanMove(ps, san)
        if mv = invalid then exit for
        ps = chessApply(ps, mv)
        ply = ply + 1
        steps.Push({ ply: ply, san: san, uci: chessMoveUci(mv), fen: chessToFen(ps), capture: ps.captured })
    end for
    return steps
end function

function chessStartFen() as string
    return "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
end function

' Últimos n caracteres (igual a Right)
function tail(text as string, n as integer) as string
    if n >= Len(text) then return text
    return Mid(text, Len(text) - n + 1)
end function
