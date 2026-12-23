' Problemas do lidraughts. A página /training traz um problema aleatório com:
'   fen:     posição antes do último lance do adversário
'   history: esse último lance do adversário (animado ao abrir, como no site)
'   color:   a cor de quem resolve
'   lines:   árvore de lances aceitos, salto a salto ("2312" -> "1203" ...),
'            começando pelo lance do jogador e terminando em "win" (resolvido)
'            ou "retry" (bom, mas há melhor)
'   branch:  a solução principal, com a FEN depois de cada salto
' Igual ao ui/puzzle do lidraughts (moveTest.ts / ctrl.ts).

sub init()
    m.board = m.top.findNode("board")
    m.cursor = m.top.findNode("cursor")
    m.selection = m.top.findNode("selection")
    m.message = m.top.findNode("message")
    m.detail = m.top.findNode("detail")
    m.hint = m.top.findNode("hint")
    m.n = 10
    m.cell = 88
    m.flipped = false
    m.fen = ""
    m.lastMove = ""
    m.cursorRow = 6
    m.cursorCol = 5
    m.selected = 0
    m.phase = "idle"
    m.loaded = false
    m.area = "board"
    m.buttonIndex = 0

    m.timer = CreateObject("roSGNode", "Timer")
    m.timer.observeField("fire", "onTimer")
    m.top.appendChild(m.timer)

    buildButtons()
    updateFocus()
end sub

sub onActive()
    if m.top.active and not m.loaded then loadPuzzle()
end sub

' ---------- Carregamento ----------

sub loadPuzzle()
    m.loaded = true
    m.timer.control = "stop"
    m.phase = "loading"
    m.selected = 0
    m.top.findNode("side").visible = false
    m.top.findNode("title").text = "Problemas"
    m.top.findNode("info").text = ""
    setMessage("Carregando um problema…", "0x9A958CFF", "")
    m.http = CreateObject("roSGNode", "HttpTask")
    m.http.observeField("response", "onPuzzle")
    m.http.request = { url: "https://lidraughts.org/training", marker: "lidraughts.puzzle = " }
    m.http.control = "run"
    updateFocus()
end sub

sub onPuzzle()
    r = m.http.response
    if r.ok <> true or r.data.data = invalid or r.data.data.puzzle = invalid then
        m.phase = "error"
        setMessage("Não consegui carregar o problema.", "0xE07A5FFF", "OK: tentar de novo")
        return
    end if
    d = r.data.data
    p = d.puzzle
    m.puzzle = p
    m.n = 10
    if p.variant <> invalid and p.variant.board <> invalid then m.n = p.variant.board.size[0]
    m.cell = 880 / m.n
    m.userColor = p.color
    m.flipped = m.userColor = "black"
    m.solution = groupBranch(p.branch)
    m.lines = p.lines
    m.moveIndex = 0
    m.onBranch = true
    m.failed = false
    m.selected = 0
    m.fen = p.fen
    m.lastMove = ""
    m.history = d.history

    m.top.findNode("title").text = "Problema #" + p.id.ToStr()
    m.top.findNode("info").text = "Nível " + p.rating.ToStr() + "  ·  tentado " + p.attempts.ToStr() + " vezes"
    piece = "w"
    text = "Você joga com as brancas"
    if m.userColor = "black" then
        piece = "b"
        text = "Você joga com as pretas"
    end if
    m.top.findNode("sidePiece").uri = "pkg:/images/piece_" + piece + ".png"
    m.top.findNode("sideText").text = text
    m.top.findNode("side").visible = true

    ' Cursor começa no meio do lado do jogador
    m.cursorRow = m.n - 3
    m.cursorCol = m.n \ 2

    ' Mostra a posição e, meio segundo depois, o último lance do adversário
    showBoard(false)
    m.phase = "intro"
    setMessage("", "0x9A958CFF", "")
    schedule("history", 0.5)
end sub

' Junta os saltos da solução em lances inteiros: [{ legs, fen, capture }]
function groupBranch(node as dynamic) as object
    moves = []
    while node <> invalid and node.uci <> invalid
        capture = node.san <> invalid and node.san.Instr("x") >= 0
        joined = false
        if moves.Count() > 0 then
            current = moves[moves.Count() - 1]
            previous = current.legs[current.legs.Count() - 1]
            if Left(node.uci, 2) = Right(previous, 2) then
                current.legs.Push(node.uci)
                current.fen = node.fen
                current.capture = current.capture or capture
                joined = true
            end if
        end if
        if not joined then moves.Push({ legs: [node.uci], fen: node.fen, capture: capture })
        node = firstChild(node)
    end while
    return moves
end function

function firstChild(node as object) as dynamic
    if node.children = invalid or node.children.Count() = 0 then return invalid
    return node.children[0]
end function

' Lances inteiros possíveis a partir de um nó de lines: [{ legs, from, to, next }]
function collectMoves(node as dynamic) as object
    result = []
    if type(node) <> "roAssociativeArray" then return result
    for each key in node
        extendMove([key], node[key], result)
    end for
    return result
end function

' Um salto continua o mesmo lance quando sai da casa onde o anterior parou
sub extendMove(legs as object, nextNode as dynamic, result as object)
    lastTo = Right(legs[legs.Count() - 1], 2)
    continued = false
    if type(nextNode) = "roAssociativeArray" then
        for each key in nextNode
            if Left(key, 2) = lastTo then
                longer = []
                longer.Append(legs)
                longer.Push(key)
                extendMove(longer, nextNode[key], result)
                continued = true
            end if
        end for
    end if
    if not continued then
        result.Push({
            legs: legs,
            from: Int(Val(Left(legs[0], 2))),
            to: Int(Val(lastTo)),
            next: nextNode
        })
    end if
end sub

' ---------- Jogo ----------

' Joga um lance já aceito: usa a FEN da solução quando é o mesmo lance,
' senão calcula a posição a partir dos saltos.
sub playMove(move as object)
    capture = false
    usedBranch = false
    if m.onBranch and m.moveIndex < m.solution.Count() then
        sol = m.solution[m.moveIndex]
        if sol.legs.Join(",") = move.legs.Join(",") then
            m.fen = sol.fen
            capture = sol.capture
            usedBranch = true
        end if
    end if
    if not usedBranch then
        m.onBranch = false
        res = applyLegs(m.fen, move.legs, m.n)
        m.fen = res.fen
        capture = res.capture
    end if
    path = Left(move.legs[0], 2)
    for each leg in move.legs
        path = path + Right(leg, 2)
    end for
    m.lastMove = path
    m.moveIndex = m.moveIndex + 1
    m.lines = move.next
    m.selected = 0
    showBoard(true)
    playSound(capture)
end sub

' Próximo lance pela solução (ou o primeiro aceito, se o jogador saiu dela)
function nextLineMove() as dynamic
    candidates = collectMoves(m.lines)
    if candidates.Count() = 0 then return invalid
    if m.onBranch and m.moveIndex < m.solution.Count() then
        wanted = m.solution[m.moveIndex].legs.Join(",")
        for each c in candidates
            if c.legs.Join(",") = wanted then return c
        end for
    end if
    return candidates[0]
end function

sub onTimer()
    if m.timerAction = "history" then
        h = m.history
        if h <> invalid and h.fen <> invalid then
            m.fen = h.fen
            if h.uci <> invalid then m.lastMove = h.uci
            showBoard(true)
            playSound(h.san <> invalid and h.san.Instr("x") >= 0)
        end if
        yourTurn()
    else if m.timerAction = "opponent" then
        move = nextLineMove()
        if move = invalid then return
        playMove(move)
        if isDone(m.lines) then
            finish()
        else
            yourTurn()
        end if
    else if m.timerAction = "solution" then
        move = nextLineMove()
        if move = invalid then
            finish()
            return
        end if
        playMove(move)
        if isDone(m.lines) then
            finish()
        else
            schedule("solution", 1.0)
        end if
    end if
    updateFocus()
end sub

sub yourTurn()
    m.phase = "play"
    text = "Sua vez: encontre o melhor lance das brancas"
    if m.userColor = "black" then text = "Sua vez: encontre o melhor lance das pretas"
    setMessage(text, "0xF0C674FF", "")
end sub

' Como no site: se a resposta do adversário já leva a "win", o problema
' termina sem jogá-la
function replyWins(node as dynamic) as boolean
    if isDone(node) then return true
    for each key in node
        if not isDone(node[key]) then return false
        if node[key] = "win" then return true
    end for
    return false
end function

function isDone(node as dynamic) as boolean
    return type(node) <> "roAssociativeArray"
end function

sub schedule(action as string, seconds as float)
    m.timerAction = action
    m.timer.duration = seconds
    m.timer.control = "stop"
    m.timer.control = "start"
end sub

sub tryMove(from as integer, dest as integer)
    found = invalid
    for each c in collectMoves(m.lines)
        if c.from = from and c.to = dest then
            found = c
            exit for
        end if
    end for

    if found = invalid then
        m.failed = true
        m.selected = 0
        setMessage("Não é esse lance. Tente de novo.", "0xE07A5FFF", "Se quiser, vá em ""Ver solução"" à direita.")
        updateFocus()
        return
    end if
    ' "retry": lance bom, mas não o melhor (não é jogado)
    retry = false
    if isDone(found.next) then retry = found.next <> "win"
    if retry then
        m.selected = 0
        setMessage("Bom lance, mas há um melhor. Tente de novo.", "0xF0C674FF", "")
        updateFocus()
        return
    end if
    playMove(found)
    if replyWins(m.lines) then
        finish()
    else
        m.phase = "busy"
        setMessage("Isso! Continue…", "0x8FBF5AFF", "")
        schedule("opponent", 0.7)
    end if
    updateFocus()
end sub

sub finish()
    if m.phase = "solution" then
        setMessage("Essa é a solução.", "0xF0C674FF", "OK: próximo problema")
    else if m.failed then
        setMessage("Resolvido, mas com erro no caminho.", "0x8FBF5AFF", "OK: próximo problema")
    else
        setMessage("Muito bem! Problema resolvido.", "0x8FBF5AFF", "OK: próximo problema")
    end if
    m.phase = "done"
    m.buttonIndex = 1
    updateFocus()
end sub

sub showSolution()
    if m.phase <> "play" and m.phase <> "busy" then return
    m.failed = true
    m.selected = 0
    m.phase = "solution"
    setMessage("Mostrando a solução…", "0x9A958CFF", "")
    schedule("solution", 0.3)
    updateFocus()
end sub

' ---------- Desenho ----------

sub showBoard(animate as boolean)
    m.board.position = { fen: m.fen, size: m.n, flipped: m.flipped, lastMove: m.lastMove, id: "puzzle" + m.puzzle.id.ToStr(), animate: animate }
end sub

sub setMessage(text as string, color as string, detail as string)
    m.message.text = text
    m.message.color = color
    m.detail.text = detail
end sub

sub buildButtons()
    container = m.top.findNode("buttons")
    m.buttons = []
    labels = ["Ver solução", "Próximo problema"]
    for i = 0 to labels.Count() - 1
        group = container.createChild("Group")
        group.translation = [0, i * 100]
        bg = group.createChild("Rectangle")
        bg.width = 420
        bg.height = 80
        label = group.createChild("Label")
        label.width = 420
        label.height = 80
        label.horizAlign = "center"
        label.vertAlign = "center"
        label.text = labels[i]
        label.font = makeFont("font:BoldSystemFontFile", 32)
        m.buttons.Push({ bg: bg, label: label })
    end for
end sub

sub updateFocus()
    focused = m.top.focused = true
    onBoard = focused and m.area = "board"
    m.cursor.visible = onBoard and m.phase <> "loading"
    m.cursor.width = m.cell
    m.cursor.height = m.cell
    m.cursor.translation = [m.cursorCol * m.cell, m.cursorRow * m.cell]

    m.selection.visible = m.selected > 0
    if m.selected > 0 then
        rc = squareRowCol(m.selected, m.n, m.flipped)
        m.selection.width = m.cell
        m.selection.height = m.cell
        m.selection.translation = [rc[1] * m.cell, rc[0] * m.cell]
    end if

    for i = 0 to m.buttons.Count() - 1
        b = m.buttons[i]
        if focused and m.area = "buttons" and i = m.buttonIndex then
            b.bg.color = "0xF0C674FF"
            b.label.color = "0x262421FF"
        else
            b.bg.color = "0x3A3631FF"
            b.label.color = "0xE8E4DCFF"
        end if
    end for

    if m.area = "buttons" then
        m.hint.text = "OK: escolher  ·  Esquerda: tabuleiro  ·  Cima: seções"
    else
        m.hint.text = "Setas: mover  ·  OK: peça e depois a casa  ·  Direita (na borda): botões"
    end if
end sub

' ---------- Controle remoto ----------

function handleKey(key as dynamic) as dynamic
    if key = "fastforward" then
        loadPuzzle()
        return true
    else if key = "play" then
        showSolution()
        return true
    end if

    if m.area = "buttons" then
        if key = "up" then
            if m.buttonIndex = 0 then return false
            m.buttonIndex = m.buttonIndex - 1
        else if key = "down" then
            if m.buttonIndex < m.buttons.Count() - 1 then m.buttonIndex = m.buttonIndex + 1
        else if key = "left" then
            m.area = "board"
        else if key = "OK" then
            if m.buttonIndex = 0 then showSolution() else loadPuzzle()
        else
            return false
        end if
        updateFocus()
        return true
    end if

    if key = "up" then
        if m.cursorRow = 0 then return false
        m.cursorRow = m.cursorRow - 1
    else if key = "down" then
        if m.cursorRow < m.n - 1 then m.cursorRow = m.cursorRow + 1
    else if key = "left" then
        if m.cursorCol > 0 then m.cursorCol = m.cursorCol - 1
    else if key = "right" then
        if m.cursorCol < m.n - 1 then
            m.cursorCol = m.cursorCol + 1
        else
            m.area = "buttons"
        end if
    else if key = "OK" then
        pressOk()
    else
        return false
    end if
    updateFocus()
    return true
end function

sub pressOk()
    if m.phase = "done" or m.phase = "error" then
        loadPuzzle()
        return
    end if
    if m.phase <> "play" then return

    row = m.cursorRow
    col = m.cursorCol
    if m.flipped then
        row = m.n - 1 - row
        col = m.n - 1 - col
    end if
    s = squareAt(row, col, m.n)
    if s = 0 then return

    pieces = parseFen(m.fen, m.n * m.n \ 2)
    mine = Left(pieces[s], 1) = Left(m.userColor, 1)
    if s = m.selected then
        m.selected = 0
    else if mine then
        m.selected = s
    else if m.selected > 0 then
        tryMove(m.selected, s)
    end if
end sub
