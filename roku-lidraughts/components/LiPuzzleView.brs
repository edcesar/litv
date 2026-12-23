' Problemas do lichess, como em lichess.org/training:
'   - a posição aparece e, meio segundo depois, o último lance do adversário;
'   - o jogador precisa achar os lances da solução (UCI), o adversário responde sozinho;
'   - um xeque-mate diferente da solução também resolve o problema;
'   - lance errado: aparece, volta, e o problema conta como errado.
' Modos: "training" (aleatório), "theme" (por tema) e "streak" (sequência que
' termina no primeiro erro, com um pulo permitido).

sub init()
    m.board = m.top.findNode("board")
    m.cursor = m.top.findNode("cursor")
    m.selection = m.top.findNode("selection")
    m.dots = m.top.findNode("dots")
    m.message = m.top.findNode("message")
    m.detail = m.top.findNode("detail")
    m.hint = m.top.findNode("hint")
    m.cell = 110
    m.flipped = false
    m.ps = invalid
    m.lastMove = ""
    m.cursorRow = 6
    m.cursorCol = 4
    m.selected = -1
    m.targets = []
    m.phase = "idle"
    m.loaded = false
    m.area = "board"
    m.buttonIndex = 0
    m.puzzleId = ""
    m.requestTag = 0

    ' Streak
    m.streakIds = []
    m.streakPos = 0
    m.streakScore = 0
    m.skipUsed = false

    m.timer = CreateObject("roSGNode", "Timer")
    m.timer.observeField("fire", "onTimer")
    m.top.appendChild(m.timer)

    m.buttonsBuilt = false
end sub

sub onActive()
    if not m.buttonsBuilt then buildButtons()
    if m.top.active and not m.loaded then restart()
    updateFocus()
end sub

' Começa do zero (novo streak / novo tema)
function restart(_ = invalid as dynamic) as dynamic
    if not m.buttonsBuilt then buildButtons()
    m.streakIds = []
    m.streakPos = 0
    m.streakScore = 0
    m.skipUsed = false
    loadPuzzle()
    return true
end function

' ---------- Carregamento ----------

sub loadPuzzle()
    m.loaded = true
    m.timer.control = "stop"
    m.phase = "loading"
    m.selected = -1
    m.targets = []
    m.puzzleId = ""
    m.top.findNode("side").visible = false
    setTitle()
    m.top.findNode("info").text = ""
    setMessage("Carregando um problema…", "0x9A958CFF", "")

    url = "https://lichess.org/api/puzzle/next"
    mode = m.top.mode
    if mode = "theme" and m.top.angle <> "" then
        url = url + "?angle=" + m.top.angle
    else if mode = "streak" then
        if m.streakIds.Count() = 0 then
            url = "https://lichess.org/api/streak"
        else if m.streakPos < m.streakIds.Count() then
            url = "https://lichess.org/api/puzzle/" + m.streakIds[m.streakPos]
        end if
    end if
    m.requestTag = m.requestTag + 1
    m.http = CreateObject("roSGNode", "LiPuzzleTask")
    m.http.observeField("response", "onPuzzle")
    m.http.request = { url: url, tag: m.requestTag }
    m.http.control = "run"
    updateFocus()
end sub

sub onPuzzle(event as object)
    r = event.getData()
    ' resposta de um pedido antigo (o jogador já pediu outro problema)
    if r = invalid or r.tag <> m.requestTag then return
    if r.ok <> true then
        m.phase = "error"
        setMessage("Não consegui carregar o problema.", "0xE07A5FFF", "OK: tentar de novo")
        updateFocus()
        return
    end if
    p = r.puzzle
    m.puzzleId = p.id
    m.solution = p.solution
    m.solIndex = 0
    m.failed = false
    m.selected = -1
    m.targets = []
    if r.streak <> invalid then
        m.streakIds = r.streak
        m.streakPos = 0
    end if

    m.finalFen = r.fen
    m.finalLastMove = r.lastMove
    m.finalCapture = r.lastCapture = true
    m.userColor = liTurn(r.fen)
    m.flipped = m.userColor = "black"

    setTitle()
    info = "Nível " + p.rating.ToStr()
    if p.plays <> invalid then info = info + "  ·  jogado " + p.plays.ToStr() + " vezes"
    m.top.findNode("info").text = info
    piece = "wk"
    text = "Você joga com as brancas"
    if m.userColor = "black" then
        piece = "bk"
        text = "Você joga com as pretas"
    end if
    m.top.findNode("sidePiece").uri = "pkg:/images/chess/" + piece + ".png"
    m.top.findNode("sideText").text = text
    m.top.findNode("side").visible = true

    ' Cursor começa no meio do lado do jogador
    m.cursorRow = 6
    m.cursorCol = 4

    ' Posição antes do último lance do adversário; o lance vem logo depois
    m.ps = chessParseFen(r.prevFen)
    m.lastMove = ""
    showBoard(false)
    m.phase = "intro"
    setMessage("", "0x9A958CFF", "")
    schedule("intro", 0.5)
    updateFocus()
end sub

sub setTitle()
    title = m.top.findNode("title")
    if m.top.mode = "streak" then
        title.text = "Streak: " + m.streakScore.ToStr()
    else if m.top.mode = "theme" then
        title.text = m.top.angleName
    else if m.puzzleId <> "" then
        title.text = "Problema #" + m.puzzleId
    else
        title.text = "Problemas"
    end if
end sub

' ---------- Jogo ----------

sub onTimer()
    action = m.timerAction
    if action = "intro" then
        m.ps = chessParseFen(m.finalFen)
        m.lastMove = m.finalLastMove
        showBoard(true)
        playSound(m.finalCapture)
        yourTurn()
    else if action = "reply" then
        playUci(m.solution[m.solIndex])
        m.solIndex = m.solIndex + 1
        if m.solIndex >= m.solution.Count() then
            solved()
        else
            yourTurn()
        end if
    else if action = "revert" then
        m.ps = m.beforeWrong
        m.lastMove = m.beforeWrongMove
        showBoard(false)
        if m.top.mode = "streak" then
            streakOver()
        else
            m.phase = "play"
        end if
    else if action = "solution" then
        if m.solIndex < m.solution.Count() then
            playUci(m.solution[m.solIndex])
            m.solIndex = m.solIndex + 1
        end if
        if m.solIndex >= m.solution.Count() then
            m.phase = "done"
            setMessage("Essa é a solução.", "0xF0C674FF", "OK: próximo problema")
            m.buttonIndex = 1
        else
            schedule("solution", 0.9)
        end if
    else if action = "next" then
        loadPuzzle()
    end if
    updateFocus()
end sub

sub yourTurn()
    m.phase = "play"
    text = "Sua vez: encontre o melhor lance das brancas"
    if m.userColor = "black" then text = "Sua vez: encontre o melhor lance das pretas"
    if m.failed then
        setMessage(text, "0xF0C674FF", "Esse problema já conta como errado.")
    else
        setMessage(text, "0xF0C674FF", "")
    end if
end sub

sub schedule(action as string, seconds as float)
    m.timerAction = action
    m.timer.duration = seconds
    m.timer.control = "stop"
    m.timer.control = "start"
end sub

sub playUci(uci as string)
    mv = chessUciMove(m.ps, uci)
    if mv = invalid then return
    m.ps = chessApply(m.ps, mv)
    m.lastMove = chessMoveUci(mv)
    showBoard(true)
    playSound(m.ps.captured = true)
end sub

' Lance do jogador (já legal)
sub userMove(mv as object)
    m.selected = -1
    m.targets = []
    expected = chessUciMove(m.ps, m.solution[m.solIndex])
    correct = expected <> invalid and expected.from = mv.from and expected.to = mv.to and expected.promo = mv.promo

    before = m.ps
    beforeMove = m.lastMove
    m.ps = chessApply(m.ps, mv)
    m.lastMove = chessMoveUci(mv)
    showBoard(true)
    playSound(m.ps.captured = true)

    if correct then
        m.solIndex = m.solIndex + 1
        if m.solIndex >= m.solution.Count() then
            solved()
        else
            m.phase = "busy"
            setMessage("Isso! Continue…", "0x8FBF5AFF", "")
            schedule("reply", 0.5)
        end if
    else if chessIsMate(m.ps) then
        ' Outro xeque-mate também vale
        solved()
    else
        m.failed = true
        m.phase = "busy"
        m.beforeWrong = before
        m.beforeWrongMove = beforeMove
        if m.top.mode = "streak" then
            setMessage("Não é esse lance.", "0xE07A5FFF", "")
        else
            setMessage("Não é esse lance. Tente de novo.", "0xE07A5FFF", "Se quiser, vá em ""Ver solução"" à direita.")
        end if
        schedule("revert", 0.8)
    end if
end sub

sub solved()
    m.phase = "done"
    if m.top.mode = "streak" then
        m.streakScore = m.streakScore + 1
        setTitle()
        setMessage("Certo! Próximo…", "0x8FBF5AFF", "")
        m.streakPos = m.streakPos + 1
        schedule("next", 1.2)
    else if m.failed then
        setMessage("Resolvido, mas com erro no caminho.", "0x8FBF5AFF", "OK: próximo problema")
        m.buttonIndex = 1
    else
        setMessage("Muito bem! Problema resolvido.", "0x8FBF5AFF", "OK: próximo problema")
        m.buttonIndex = 1
    end if
end sub

sub streakOver()
    m.phase = "over"
    setMessage("Fim do streak! Você acertou " + m.streakScore.ToStr() + ".", "0xE07A5FFF", "OK: começar um novo streak")
    m.buttonIndex = 1
end sub

sub showSolution()
    if m.phase <> "play" then return
    m.failed = true
    m.selected = -1
    m.targets = []
    m.phase = "solution"
    setMessage("Mostrando a solução…", "0x9A958CFF", "")
    schedule("solution", 0.3)
    updateFocus()
end sub

' Streak: pula o problema atual (uma vez por streak)
sub skipPuzzle()
    if m.skipUsed or m.phase = "loading" or m.phase = "over" then return
    m.skipUsed = true
    m.streakPos = m.streakPos + 1
    loadPuzzle()
end sub

' ---------- Desenho ----------

sub showBoard(animate as boolean)
    check = ""
    if chessInCheck(m.ps) then check = chessSquareName(chessKing(m.ps, m.ps.turn))
    m.board.position = { fen: chessToFen(m.ps), flipped: m.flipped, lastMove: m.lastMove, id: "puzzle" + m.puzzleId, animate: animate, check: check }
end sub

sub setMessage(text as string, color as string, detail as string)
    m.message.text = text
    m.message.color = color
    m.detail.text = detail
end sub

function buttonLabels() as object
    if m.top.mode = "streak" then return ["Pular este (1 vez)", "Novo streak"]
    return ["Ver solução", "Próximo problema"]
end function

sub buildButtons()
    m.buttonsBuilt = true
    container = m.top.findNode("buttons")
    m.buttons = []
    labels = buttonLabels()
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

' Casa na tela (linha, coluna) -> índice 0..63
function screenSquare(row as integer, col as integer) as integer
    if m.flipped then return row * 8 + (7 - col)
    return (7 - row) * 8 + col
end function

function squareScreen(sq as integer) as object
    if m.flipped then return [sq \ 8, 7 - (sq mod 8)]
    return [7 - (sq \ 8), sq mod 8]
end function

sub updateFocus()
    if not m.buttonsBuilt then return
    focused = m.top.focused = true
    onBoard = focused and m.area = "board"
    m.cursor.visible = onBoard and m.phase <> "loading"
    m.cursor.width = m.cell
    m.cursor.height = m.cell
    m.cursor.translation = [m.cursorCol * m.cell, m.cursorRow * m.cell]

    m.selection.visible = m.selected >= 0
    if m.selected >= 0 then
        rc = squareScreen(m.selected)
        m.selection.width = m.cell
        m.selection.height = m.cell
        m.selection.translation = [rc[1] * m.cell, rc[0] * m.cell]
    end if

    ' Destinos possíveis da peça escolhida (como os pontinhos do site)
    used = 0
    for each mv in m.targets
        rc = squareScreen(mv.to)
        dot = invalid
        if used < m.dots.getChildCount() then
            dot = m.dots.getChild(used)
        else
            dot = m.dots.createChild("Poster")
            dot.uri = "pkg:/images/dot.png"
            dot.blendColor = "0x14551EFF"
            dot.opacity = 0.6
        end if
        dot.width = m.cell
        dot.height = m.cell
        dot.translation = [rc[1] * m.cell, rc[0] * m.cell]
        dot.visible = true
        used = used + 1
    end for
    for i = used to m.dots.getChildCount() - 1
        m.dots.getChild(i).visible = false
    end for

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
    if m.top.mode = "streak" and m.skipUsed then m.buttons[0].label.color = "0x6B665EFF"

    if m.area = "buttons" then
        m.hint.text = "OK: escolher  ·  Esquerda: tabuleiro  ·  Cima: seções"
    else
        m.hint.text = "Setas: mover  ·  OK: peça e depois a casa  ·  Direita (na borda): botões"
    end if
end sub

' ---------- Controle remoto ----------

function handleKey(key as dynamic) as dynamic
    if m.area = "buttons" then
        if key = "up" then
            if m.buttonIndex = 0 then return false
            m.buttonIndex = m.buttonIndex - 1
        else if key = "down" then
            if m.buttonIndex < m.buttons.Count() - 1 then m.buttonIndex = m.buttonIndex + 1
        else if key = "left" then
            m.area = "board"
        else if key = "OK" then
            pressButton(m.buttonIndex)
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
        if m.cursorRow < 7 then m.cursorRow = m.cursorRow + 1
    else if key = "left" then
        if m.cursorCol > 0 then m.cursorCol = m.cursorCol - 1
    else if key = "right" then
        if m.cursorCol < 7 then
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

sub pressButton(index as integer)
    if m.top.mode = "streak" then
        if index = 0 then
            skipPuzzle()
        else
            restart()
        end if
    else
        if index = 0 then showSolution() else loadPuzzle()
    end if
end sub

sub pressOk()
    if m.phase = "over" then
        restart()
        return
    end if
    if m.phase = "done" or m.phase = "error" then
        if m.top.mode = "streak" and m.phase = "done" then return
        loadPuzzle()
        return
    end if
    if m.phase <> "play" then return

    sq = screenSquare(m.cursorRow, m.cursorCol)
    piece = m.ps.board[sq]
    mine = piece <> "" and Left(piece, 1) = Left(m.userColor, 1)
    if sq = m.selected then
        m.selected = -1
        m.targets = []
    else if mine then
        m.selected = sq
        m.targets = []
        seen = {}
        for each mv in chessLegalMoves(m.ps, sq)
            key = mv.to.ToStr()
            if not seen.DoesExist(key) then
                seen[key] = true
                m.targets.Push(mv)
            end if
        end for
    else if m.selected >= 0 then
        chosen = invalid
        for each mv in chessLegalMoves(m.ps, m.selected)
            if mv.to = sq then
                ' Promoção: a peça da solução, senão dama
                if chosen = invalid or mv.promo = "q" then chosen = mv
                expected = m.solution[m.solIndex]
                if Len(expected) > 4 and mv.promo = Mid(expected, 5, 1) then
                    chosen = mv
                    exit for
                end if
            end if
        end for
        if chosen <> invalid then userMove(chosen)
    end if
end sub
