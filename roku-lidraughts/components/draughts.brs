' Funções de damas compartilhadas entre os componentes.

' FEN de damas: "W:W31,32,K45:B1,2,3:H0:F1" (K = dama, aceita intervalos "1-20").
' Devolve um array indexado pela casa com "w", "b", "wk", "bk" ou "".
function parseFen(fen as string, squares as integer) as object
    pieces = []
    for i = 0 to squares
        pieces.Push("")
    end for
    parts = fen.Split(":")
    for i = 1 to parts.Count() - 1
        part = parts[i]
        side = LCase(Left(part, 1))
        if side = "w" or side = "b" then
            for each token in Mid(part, 2).Split(",")
                suffix = ""
                if Left(token, 1) = "K" then
                    suffix = "k"
                    token = Mid(token, 2)
                end if
                if token <> "" then
                    bounds = token.Split("-")
                    first = Int(Val(bounds[0]))
                    last = first
                    if bounds.Count() > 1 then last = Int(Val(bounds[1]))
                    for sq = first to last
                        if sq >= 1 and sq <= squares then pieces[sq] = side + suffix
                    end for
                end if
            end for
        end if
    end for
    return pieces
end function

' Linha e coluna da casa escura "sq" (casa 1 no alto, lado das pretas)
function squareRowCol(sq as integer, n as integer, flipped as boolean) as object
    perRow = n \ 2
    row = (sq - 1) \ perRow
    col = ((sq - 1) mod perRow) * 2
    if row mod 2 = 0 then col = col + 1
    if flipped then
        row = n - 1 - row
        col = n - 1 - col
    end if
    return [row, col]
end function

' Casas do último lance: "0308" -> [3, 8]
function lastMoveSquares(lastMove as string) as object
    squares = []
    for i = 1 to Len(lastMove) - 1 step 2
        squares.Push(Int(Val(Mid(lastMove, i, 2))))
    end for
    return squares
end function

' Lado a jogar a partir da FEN ("W:..." ou "B:...")
function turnFromFen(fen as string) as string
    if UCase(Left(fen, 1)) = "B" then return "black"
    return "white"
end function

function otherColor(color as string) as string
    if color = "white" then return "black"
    return "white"
end function

function formatClock(seconds as float) as string
    if seconds < 0 then seconds = 0
    total = Int(seconds)
    mins = total \ 60
    secs = total mod 60
    text = mins.ToStr() + ":"
    if secs < 10 then text = text + "0"
    text = text + secs.ToStr()
    if seconds < 10 then text = text + "." + Int((seconds - total) * 10).ToStr()
    return text
end function

function translateName(name as string) as string
    if name = "Anonymous" then return "Anônimo"
    if Left(name, 10) = "A.I. level" then return "Computador nível " + Mid(name, 12)
    return name
end function

' ---------- Dados de uma partida (JSON do lidraughts) ----------

function buildState(d as object) as object
    game = d.game
    state = {
        id: game.id,
        fen: game.fen,
        lastMove: "",
        turn: game.player,
        orientation: "white",
        size: 10,
        variant: "",
        speed: "",
        status: "",
        winner: "",
        clockRunning: false,
        clockWhite: -1,
        clockBlack: -1,
        clockInitial: 0,
        clockIncrement: 0,
        white: { name: "?", rating: "" },
        black: { name: "?", rating: "" }
    }
    if game.lastMove <> invalid then state.lastMove = game.lastMove
    if d.orientation <> invalid then state.orientation = d.orientation
    if game.variant <> invalid then
        state.variant = game.variant.key
        if game.variant.board <> invalid and game.variant.board.size <> invalid then state.size = game.variant.board.size[0]
    end if
    if game.speed <> invalid then state.speed = game.speed
    if game.status <> invalid then state.status = game.status.name
    if game.winner <> invalid then state.winner = game.winner
    if d.clock <> invalid then
        state.clockRunning = d.clock.running = true
        state.clockWhite = d.clock.white
        state.clockBlack = d.clock.black
        state.clockInitial = d.clock.initial
        state.clockIncrement = d.clock.increment
    end if

    for each p in [d.player, d.opponent]
        if p <> invalid and p.color <> invalid then state[p.color] = playerInfo(p)
    end for
    return state
end function

function playerInfo(p as object) as object
    info = { name: "Anônimo", rating: "" }
    if p.user <> invalid then
        info.name = p.user.username
        if p.user.title <> invalid then info.name = p.user.title + " " + info.name
    else if p.ai <> invalid then
        info.name = "Computador nível " + p.ai.ToStr()
    else if p.name <> invalid then
        info.name = p.name
    end if
    if p.rating <> invalid then info.rating = p.rating.ToStr()
    if p.user <> invalid and p.user.profile <> invalid and p.user.profile.country <> invalid then
        info.rating = info.rating + "  ·  " + p.user.profile.country
    end if
    return info
end function

function isPlaying(status as string) as boolean
    return status = "started" or status = "created"
end function

function statusText(s as object) as string
    if isPlaying(s.status) then
        if s.turn = "white" then return "Ao vivo · vez das brancas"
        return "Ao vivo · vez das pretas"
    end if

    reasons = {
        aborted: "Partida cancelada",
        mate: "Sem lances possíveis",
        resign: "Desistência",
        stalemate: "Sem lances possíveis",
        timeout: "Abandonou a partida",
        draw: "Empate",
        outoftime: "Tempo esgotado",
        cheat: "Trapaça detectada",
        nostart: "Partida não começou",
        variantend: "Fim da variante"
    }
    text = "Partida encerrada"
    if reasons.DoesExist(s.status) then text = reasons[s.status]
    if s.winner = "white" then text = text + " · brancas vencem"
    if s.winner = "black" then text = text + " · pretas vencem"
    return text
end function

function gameDescription(s as object) as string
    variants = {
        standard: "Internacional",
        frisian: "Frísia",
        frysk: "Frysk!",
        antidraughts: "Antidamas",
        breakthrough: "Breakthrough",
        russian: "Russa",
        brazilian: "Brasileira",
        fromposition: "Posição personalizada"
    }
    speeds = {
        ultrabullet: "UltraBullet",
        bullet: "Bullet",
        blitz: "Blitz",
        rapid: "Rápida",
        classical: "Clássica",
        correspondence: "Por correspondência"
    }
    parts = []
    if speeds.DoesExist(s.speed) then parts.Push(speeds[s.speed])
    if s.clockInitial > 0 or s.clockIncrement > 0 then
        parts.Push((s.clockInitial \ 60).ToStr() + "+" + s.clockIncrement.ToStr())
    end if
    if variants.DoesExist(s.variant) then parts.Push(variants[s.variant])
    return parts.Join("  ·  ")
end function

' Resultado curto para a miniatura de uma partida encerrada
function resultText(status as string, winner as string) as string
    if winner = "white" then return "Brancas vencem"
    if winner = "black" then return "Pretas vencem"
    if status = "draw" or status = "stalemate" then return "Empate"
    if status = "aborted" or status = "nostart" or status = "noStart" then return "Cancelada"
    return "Encerrada"
end function

' "som ligado" / "som desligado", conforme a preferência global
function soundState() as string
    if m.global.sound = true then return "som ligado"
    return "som desligado"
end function

' ---------- Utilidades de interface ----------

function makeFont(uri as string, size as integer) as object
    font = CreateObject("roSGNode", "Font")
    font.uri = uri
    font.size = size
    return font
end function

' "23. 28x19" para as brancas, "23... 14x23" para as pretas
function moveLabel(entry as object) as string
    if entry.pending = true then return "Lance mais recente"
    number = ((entry.ply + 1) \ 2).ToStr()
    if entry.ply mod 2 = 1 then return number + ". " + entry.san
    return number + "... " + entry.san
end function

' Tira emojis e símbolos que a fonte da TV não tem (viram quadradinhos)
function stripSymbols(text as string) as string
    ' Texto só com ASCII: nada a tirar
    if m.nonAscii = invalid then m.nonAscii = CreateObject("roRegex", "[^\x00-\x7F]", "")
    if not m.nonAscii.IsMatch(text) then return collapseSpaces(text)
    kept = []
    for each c in text.Split("")
        code = Asc(c)
        if code < &h2190 or (code >= &h3000 and code < &hD800) or (code >= &hF900 and code < &hFE00) then kept.Push(c)
    end for
    return collapseSpaces(kept.Join(""))
end function

function collapseSpaces(text as string) as string
    out = text
    while out.Instr("  ") >= 0
        out = out.Replace("  ", " ")
    end while
    return out.Trim()
end function

' Toca o som de lance ou de captura da tela (nós moveSound e captureSound)
sub playSound(capture as boolean)
    if m.global.sound <> true then return
    sound = m.top.findNode("moveSound")
    if capture then sound = m.top.findNode("captureSound")
    sound.control = "stop"
    sound.control = "play"
end sub

' ---------- Geometria do tabuleiro ----------

' Casa escura na linha/coluna (sem girar), ou 0 se a casa for clara
function squareAt(row as integer, col as integer, n as integer) as integer
    if row < 0 or col < 0 or row >= n or col >= n then return 0
    if (row + col) mod 2 = 0 then return 0
    return row * (n \ 2) + col \ 2 + 1
end function

' Aplica um lance (lista de saltos "2312", "1203"...) a uma FEN, sem conferir se é legal.
' Remove as peças puladas e promove a dama na última linha. Devolve { fen, capture }.
function applyLegs(fen as string, legs as object, n as integer) as object
    squares = n * n \ 2
    pieces = parseFen(fen, squares)
    captured = 0
    last = 0
    for each leg in legs
        path = lastMoveSquares(leg)
        for k = 0 to path.Count() - 2
            a = path[k]
            b = path[k + 1]
            piece = pieces[a]
            pieces[a] = ""
            ra = squareRowCol(a, n, false)
            rb = squareRowCol(b, n, false)
            dr = Sgn(rb[0] - ra[0])
            dc = Sgn(rb[1] - ra[1])
            r = ra[0] + dr
            c = ra[1] + dc
            while r <> rb[0] and r >= 0 and r < n
                s = squareAt(r, c, n)
                if s > 0 and pieces[s] <> "" then
                    pieces[s] = ""
                    captured = captured + 1
                end if
                r = r + dr
                c = c + dc
            end while
            pieces[b] = piece
            last = b
        end for
    end for

    turn = "W"
    if last > 0 then
        piece = pieces[last]
        row = squareRowCol(last, n, false)[0]
        if piece = "w" and row = 0 then pieces[last] = "wk"
        if piece = "b" and row = n - 1 then pieces[last] = "bk"
        if Left(piece, 1) = "w" then turn = "B"
    end if
    return { fen: fenFromPieces(pieces, squares, turn), capture: captured > 0 }
end function

function fenFromPieces(pieces as object, squares as integer, turn as string) as string
    white = []
    black = []
    for s = 1 to squares
        p = pieces[s]
        token = s.ToStr()
        if Len(p) = 2 then token = "K" + token
        if Left(p, 1) = "w" then white.Push(token)
        if Left(p, 1) = "b" then black.Push(token)
    end for
    return turn + ":W" + white.Join(",") + ":B" + black.Join(",")
end function

' Ângulo (radianos) do vetor x, y
function angleOf(y as float, x as float) as float
    pi = 3.14159265
    if x > 0 then return Atn(y / x)
    if x < 0 and y >= 0 then return Atn(y / x) + pi
    if x < 0 then return Atn(y / x) - pi
    if y > 0 then return pi / 2
    if y < 0 then return -pi / 2
    return 0
end function
