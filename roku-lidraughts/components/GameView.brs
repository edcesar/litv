sub init()
    m.board = m.top.findNode("board")
    m.gameInfo = m.top.findNode("gameInfo")
    m.status = m.top.findNode("status")
    m.state = invalid
    ' Índice em steps do lance exibido; invalid = acompanhando ao vivo
    m.viewIndex = invalid
    m.moveInfo = m.top.findNode("moveInfo")
    m.hint = m.top.findNode("hint")
    m.clockStamp = CreateObject("roTimespan")
    ' Índice em steps do lance mostrado ao vivo. Quando chegam vários lances de
    ' uma vez, eles são mostrados um a um (replayTimer) até alcançar o último.
    m.liveIndex = invalid
    m.replayTimer = CreateObject("roSGNode", "Timer")
    m.replayTimer.duration = 0.3
    m.replayTimer.repeat = true
    m.replayTimer.observeField("fire", "replayStep")
    m.top.appendChild(m.replayTimer)
    m.moveSound = m.top.findNode("moveSound")
    m.captureSound = m.top.findNode("captureSound")
    m.soundInfo = m.top.findNode("soundInfo")
    m.global.observeField("sound", "updateSoundInfo")
    updateSoundInfo()

    ' Relógios descontados localmente entre uma leitura e outra
    m.clockTimer = CreateObject("roSGNode", "Timer")
    m.clockTimer.duration = 0.25
    m.clockTimer.repeat = true
    m.clockTimer.observeField("fire", "updateClocks")
    m.clockTimer.control = "start"

    ' Mesma tela para damas (GameView) e xadrez (LiGameView)
    m.chess = m.top.subtype() = "LiGameView"
    taskType = "GameTask"
    if m.chess then taskType = "LiGameTask"
    m.task = CreateObject("roSGNode", taskType)
    m.task.observeField("game", "onGame")
    m.task.observeField("error", "onError")
    m.task.control = "run"
end sub

sub onGameRef()
    ref = m.top.gameRef
    m.state = invalid
    m.viewIndex = invalid
    m.liveIndex = invalid
    m.replayTimer.control = "stop"
    m.moveInfo.text = ""
    m.hint.text = ""
    if m.chess then
        m.board.position = { fen: "8/8/8/8/8/8/8/8 w - - 0 1" }
    else
        m.board.position = { fen: "W:W:B", size: 10 }
    end if
    for each id in ["topName", "topRating", "topClock", "bottomName", "bottomRating", "bottomClock"]
        m.top.findNode(id).text = ""
    end for
    for each id in ["topClockBg", "bottomClockBg"]
        m.top.findNode(id).color = "0x3A3631FF"
    end for
    m.gameInfo.text = ""
    m.status.text = "Carregando a partida…"
    m.task.gameRef = ref
end sub

sub onError()
    m.status.text = m.task.error
end sub

sub onGame()
    s = m.task.game
    ref = m.top.gameRef
    if ref = invalid or ref.id <> s.id then return
    m.state = s
    m.clockStamp.Mark()

    last = lastIndex()
    if m.liveIndex = invalid or m.liveIndex > last then
        ' Partida acabou de abrir: vai direto para a posição atual, sem som
        m.liveIndex = last
        if m.viewIndex = invalid then showPosition(false)
    else if m.viewIndex <> invalid then
        ' Vendo o histórico: o tabuleiro fica no lance escolhido, só o contador muda
        m.liveIndex = last
        updateMoveInfo()
    else if last > m.liveIndex then
        ' Lances novos: um de cada vez. Se ficou muito para trás, pula para perto do fim
        if last - m.liveIndex > 6 then m.liveIndex = last - 3
        if m.replayTimer.control <> "start" then
            replayStep()
            if m.liveIndex < last then m.replayTimer.control = "start"
        end if
    else
        showPosition(false)
    end if

    ' Jogador de baixo é o lado da orientação do tabuleiro
    bottom = s.orientation
    top = otherColor(bottom)
    m.top.findNode("topName").text = s[top].name
    m.top.findNode("topRating").text = playerLine(top, s[top].rating)
    m.top.findNode("bottomName").text = s[bottom].name
    m.top.findNode("bottomRating").text = playerLine(bottom, s[bottom].rating)

    if s.description <> invalid then m.gameInfo.text = s.description else m.gameInfo.text = gameDescription(s)
    if s.statusLabel <> invalid then m.status.text = s.statusLabel else m.status.text = statusText(s)
    updateClocks()
end sub

function lastIndex() as integer
    s = m.state
    if s = invalid or s.steps = invalid or s.steps.Count() = 0 then return 0
    return s.steps.Count() - 1
end function

' Mostra o próximo lance que ainda não apareceu na tela
sub replayStep()
    last = lastIndex()
    if m.viewIndex <> invalid or m.liveIndex >= last then
        m.replayTimer.control = "stop"
        return
    end if
    m.liveIndex = m.liveIndex + 1
    showPosition(true)
    playMoveSound(m.state.steps[m.liveIndex])
    if m.liveIndex >= last then m.replayTimer.control = "stop"
end sub

sub updateClocks()
    s = m.state
    if s = invalid then return
    bottom = s.orientation
    setClock("top", s, otherColor(bottom))
    setClock("bottom", s, bottom)
end sub

sub setClock(position as string, s as object, color as string)
    label = m.top.findNode(position + "Clock")
    bg = m.top.findNode(position + "ClockBg")
    seconds = s.clockWhite
    if color = "black" then seconds = s.clockBlack
    if seconds < 0 then
        label.text = "—"
        bg.color = "0x3A3631FF"
        return
    end if

    active = s.clockRunning and isPlaying(s.status) and s.turn = color
    if active then
        seconds = seconds - m.clockStamp.TotalMilliseconds() / 1000
        bg.color = "0x7A9A3AFF"
        if seconds < 20 then bg.color = "0xB0483AFF"
    else
        bg.color = "0x3A3631FF"
    end if
    label.text = formatClock(seconds)
end sub

' ---------- Histórico de lances ----------

function handleKey(key as dynamic) as dynamic
    s = m.state
    if s = invalid or s.steps = invalid or s.steps.Count() = 0 then return false
    last = s.steps.Count() - 1
    current = last
    if m.viewIndex <> invalid then current = m.viewIndex

    if key = "left" then
        if current > 0 then
            m.viewIndex = current - 1
            showPosition(false)
            playMoveSound(s.steps[m.viewIndex])
        end if
    else if key = "right" then
        if m.viewIndex <> invalid then
            m.viewIndex = current + 1
            playMoveSound(s.steps[m.viewIndex])
            if m.viewIndex >= last then
                m.viewIndex = invalid
                m.liveIndex = last
            end if
            showPosition(true)
        end if
    else if key = "up" then
        m.viewIndex = 0
        showPosition(false)
    else if key = "down" or key = "OK" then
        if m.viewIndex <> invalid then
            m.viewIndex = invalid
            m.liveIndex = last
            showPosition(false)
        end if
    else
        return false
    end if
    return true
end function

' Desenha o lance atual (ao vivo) ou o escolhido no histórico
sub showPosition(animate as boolean)
    s = m.state
    fen = s.fen
    lastMove = s.lastMove
    index = m.viewIndex
    ' Ao vivo, mas ainda mostrando os lances que chegaram juntos
    if index = invalid and m.liveIndex <> invalid and m.liveIndex < lastIndex() then index = m.liveIndex
    if index <> invalid then
        entry = s.steps[index]
        fen = entry.fen
        lastMove = entry.uci
    end if
    check = ""
    if index = invalid and s.check <> invalid then check = s.check
    m.board.position = { fen: fen, size: s.size, flipped: s.orientation = "black", lastMove: lastMove, id: s.id, animate: animate, check: check }
    updateMoveInfo()
end sub

sub updateMoveInfo()
    s = m.state
    steps = s.steps
    if steps = invalid or steps.Count() = 0 then
        m.moveInfo.text = ""
        m.hint.text = "Voltar: escolher outra partida"
        return
    end if
    last = steps.Count() - 1
    total = steps[last].ply

    if m.viewIndex = invalid then
        m.moveInfo.color = "0xFFFFFFFF"
        shown = last
        if m.liveIndex <> invalid and m.liveIndex < last then shown = m.liveIndex
        if total = 0 then
            m.moveInfo.text = "Nenhum lance ainda"
        else
            m.moveInfo.text = moveLabel(steps[shown]) + "   ·   último lance"
        end if
        m.hint.text = "Esquerda: lances anteriores  ·  Cima: início  ·  Voltar: grade"
    else
        m.moveInfo.color = "0xF0C674FF"
        entry = steps[m.viewIndex]
        if entry.ply = 0 then
            m.moveInfo.text = "Posição inicial   ·   " + total.ToStr() + " lances"
        else
            m.moveInfo.text = moveLabel(entry) + "   ·   lance " + entry.ply.ToStr() + " de " + total.ToStr()
        end if
        m.hint.text = "Esquerda / direita: lances  ·  Baixo ou OK: ao vivo  ·  Voltar: grade"
    end if
end sub

' Toca o som de lance ou de captura, se o som estiver ligado
sub playMoveSound(entry as object)
    if m.global.sound <> true or entry.ply = 0 then return
    sound = m.moveSound
    if entry.san.InStr("x") >= 0 then sound = m.captureSound
    sound.control = "stop"
    sound.control = "play"
end sub

sub updateSoundInfo()
    m.soundInfo.text = "*: " + soundState()
end sub

function playerLine(color as string, rating as string) as string
    text = "Pretas"
    if color = "white" then text = "Brancas"
    if rating <> "" then text = text + "  ·  " + rating
    return text
end function
