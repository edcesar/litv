sub init()
    m.channels = [
        { key: "best", label: "Destaques" },
        { key: "bullet", label: "Bullet" },
        { key: "blitz", label: "Blitz" },
        { key: "rapid", label: "Rápidas" },
        { key: "classical", label: "Clássicas" },
        { key: "frisian", label: "Frísia" },
        { key: "antidraughts", label: "Antidamas" },
        { key: "brazilian", label: "Brasileira" },
        { key: "russian", label: "Russa" }
    ]
    m.columns = 5
    m.maxTiles = 15
    m.tabIndex = 0
    m.focusArea = "grid"
    m.focusIndex = 0
    ' true quando o foco foi para as abas só porque a grade estava vazia
    m.autoTabs = false
    m.games = []
    m.message = m.top.findNode("message")
    m.hint = m.top.findNode("hint")
    m.stamp = CreateObject("roTimespan")

    buildTabs()
    buildTiles()

    m.task = CreateObject("roSGNode", "GamesTask")
    m.task.observeField("games", "onGames")
    m.task.observeField("error", "onError")
    m.task.control = "run"

    m.clockTimer = CreateObject("roSGNode", "Timer")
    m.clockTimer.duration = 0.5
    m.clockTimer.repeat = true
    m.clockTimer.observeField("fire", "updateClocks")
    m.clockTimer.control = "start"
end sub

' ---------- Montagem ----------

sub buildTabs()
    container = m.top.findNode("tabs")
    m.tabs = []
    for i = 0 to m.channels.Count() - 1
        group = container.createChild("Group")
        group.translation = [i * 196, 0]
        bg = group.createChild("Rectangle")
        bg.width = 186
        bg.height = 56
        label = group.createChild("Label")
        label.width = 186
        label.height = 52
        label.horizAlign = "center"
        label.vertAlign = "center"
        label.text = m.channels[i].label
        label.font = makeFont("font:BoldSystemFontFile", 30)
        line = group.createChild("Rectangle")
        line.width = 186
        line.height = 4
        line.translation = [0, 52]
        line.color = "0xF0C674FF"
        m.tabs.Push({ bg: bg, label: label, line: line })
    end for
end sub

sub buildTiles()
    container = m.top.findNode("tiles")
    m.tiles = []
    for i = 0 to m.maxTiles - 1
        group = container.createChild("Group")
        group.translation = [(i mod m.columns) * 360, (i \ m.columns) * 300]
        group.visible = false

        ring = group.createChild("Rectangle")
        ring.translation = [-6, -6]
        ring.width = 342
        ring.height = 300
        ring.color = "0xF0C674FF"
        ring.visible = false
        bg = group.createChild("Rectangle")
        bg.width = 330
        bg.height = 288
        bg.color = "0x302E2AFF"

        board = group.createChild("MiniBoard")
        board.boardSize = 220
        board.translation = [55, 34]

        ' Faixa com o resultado das partidas encerradas
        result = group.createChild("Group")
        result.translation = [55, 124]
        band = result.createChild("Rectangle")
        band.width = 220
        band.height = 40
        band.color = "0x1A1917E0"
        resultLabel = result.createChild("Label")
        resultLabel.width = 220
        resultLabel.height = 40
        resultLabel.horizAlign = "center"
        resultLabel.vertAlign = "center"
        resultLabel.color = "0xF0C674FF"
        resultLabel.font = makeFont("font:BoldSystemFontFile", 24)

        m.tiles.Push({
            group: group,
            ring: ring,
            board: board,
            result: result,
            resultLabel: resultLabel,
            topName: tileLabel(group, 12, 0, 228, "font:SystemFontFile", "left"),
            topClock: tileLabel(group, 240, 0, 78, "font:BoldSystemFontFile", "right"),
            bottomName: tileLabel(group, 12, 254, 228, "font:SystemFontFile", "left"),
            bottomClock: tileLabel(group, 240, 254, 78, "font:BoldSystemFontFile", "right")
        })
    end for
end sub

function tileLabel(parent as object, x as integer, y as integer, width as integer, fontUri as string, align as string) as object
    label = parent.createChild("Label")
    label.translation = [x, y]
    label.width = width
    label.height = 34
    label.vertAlign = "center"
    label.horizAlign = align
    label.color = "0xE8E4DCFF"
    label.font = makeFont(fontUri, 24)
    return label
end function

' ---------- Dados ----------

sub onChannel()
    for i = 0 to m.channels.Count() - 1
        if m.channels[i].key = m.top.channel then m.tabIndex = i
    end for
    m.games = []
    m.focusIndex = 0
    render()
    m.message.text = "Carregando…"
    if m.top.active then m.task.channel = m.top.channel
end sub

sub onActive()
    if m.top.active then
        m.task.channel = m.top.channel
    else
        m.task.channel = ""
    end if
end sub

sub onError()
    if m.games.Count() = 0 then m.message.text = m.task.error
end sub

sub onGames()
    data = m.task.games
    if data.channel <> m.top.channel then return

    ' As partidas ficam sempre na mesma posição (GamesTask), então o foco também
    m.games = data.list
    if m.games.Count() > m.maxTiles then m.games = sliceGames(m.games, m.maxTiles)
    m.stamp.Mark()
    render()
end sub

function sliceGames(list as object, count as integer) as object
    result = []
    for i = 0 to count - 1
        result.Push(list[i])
    end for
    return result
end function

' ---------- Desenho ----------

sub render()
    count = m.games.Count()
    if m.focusIndex >= count then m.focusIndex = count - 1
    if m.focusIndex < 0 then m.focusIndex = 0
    if count = 0 and m.focusArea = "grid" then
        m.focusArea = "tabs"
        m.autoTabs = true
    else if count > 0 and m.autoTabs then
        m.focusArea = "grid"
        m.autoTabs = false
    end if

    for i = 0 to m.maxTiles - 1
        tile = m.tiles[i]
        if i < count then
            g = m.games[i]
            top = otherColor(g.orientation)
            tile.topName.text = g[top]
            tile.bottomName.text = g[g.orientation]
            tile.board.position = { fen: g.fen, size: g.size, flipped: g.orientation = "black", lastMove: g.lastMove, id: g.id, animate: true }
            finished = g.finished = true
            tile.result.visible = finished
            if finished then
                tile.resultLabel.text = g.result
                tile.board.opacity = 0.55
            else
                tile.board.opacity = 1
            end if
            tile.group.visible = true
        else
            tile.group.visible = false
        end if
    end for

    if count = 0 then
        m.message.text = "Nenhuma partida ao vivo em " + m.channels[m.tabIndex].label + " agora"
    else
        m.message.text = ""
    end if
    updateClocks()
    updateFocus()
end sub

sub updateClocks()
    elapsed = m.stamp.TotalMilliseconds() / 1000
    for i = 0 to m.games.Count() - 1
        g = m.games[i]
        tile = m.tiles[i]
        top = otherColor(g.orientation)
        setTileClock(tile.topClock, g, top, elapsed)
        setTileClock(tile.bottomClock, g, g.orientation, elapsed)
    end for
end sub

sub setTileClock(label as object, g as object, color as string, elapsed as float)
    seconds = g["clock" + color]
    if seconds = invalid or seconds < 0 then
        label.text = ""
        return
    end if
    if g.turn = color and g.finished <> true then
        seconds = seconds - elapsed
        label.color = "0xF0C674FF"
    else
        label.color = "0x9A958CFF"
    end if
    label.text = formatClock(seconds)
end sub

sub updateFocus()
    for i = 0 to m.tabs.Count() - 1
        tabNodes = m.tabs[i]
        selected = i = m.tabIndex
        focused = selected and m.focusArea = "tabs" and m.top.focused
        tabNodes.line.visible = selected
        if focused then
            tabNodes.bg.color = "0x4A463FFF"
        else
            tabNodes.bg.color = "0x00000000"
        end if
        if selected then
            tabNodes.label.color = "0xFFFFFFFF"
        else
            tabNodes.label.color = "0x8A857CFF"
        end if
    end for
    for i = 0 to m.maxTiles - 1
        m.tiles[i].ring.visible = m.focusArea = "grid" and i = m.focusIndex and m.top.focused
    end for
    if not m.top.focused then
        m.hint.text = ""
        return
    else if m.focusArea = "tabs" then
        m.hint.text = "Baixo: partidas  ·  Cima: seções"
    else
        m.hint.text = "OK: assistir  ·  Cima: canais"
    end if
end sub

' ---------- Controle remoto ----------

function handleKey(key as dynamic) as dynamic
    count = m.games.Count()
    if m.focusArea = "tabs" then
        if key = "left" and m.tabIndex > 0 then
            m.top.channel = m.channels[m.tabIndex - 1].key
            updateFocus()
            return true
        else if key = "right" and m.tabIndex < m.channels.Count() - 1 then
            m.top.channel = m.channels[m.tabIndex + 1].key
            updateFocus()
            return true
        else if (key = "down" or key = "OK") and count > 0 then
            m.focusArea = "grid"
            m.autoTabs = false
            updateFocus()
            return true
        end if
        return key <> "back" and key <> "up"
    end if

    col = m.focusIndex mod m.columns
    if key = "left" and col > 0 then
        m.focusIndex = m.focusIndex - 1
    else if key = "right" and col < m.columns - 1 and m.focusIndex + 1 < count then
        m.focusIndex = m.focusIndex + 1
    else if key = "up" then
        if m.focusIndex >= m.columns then
            m.focusIndex = m.focusIndex - m.columns
        else
            m.focusArea = "tabs"
            m.autoTabs = false
        end if
    else if key = "down" and m.focusIndex + m.columns < count then
        m.focusIndex = m.focusIndex + m.columns
    else if key = "OK" and m.focusIndex < count then
        g = m.games[m.focusIndex]
        m.top.selected = { id: g.id, color: g.orientation }
    else if key = "back" then
        return false
    end if
    updateFocus()
    return true
end function
