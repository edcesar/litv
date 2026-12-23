' O lidraughts não tem API com a lista de partidas ao vivo, então a página
' /games/<canal> é lida e as miniaturas (data-state de cada "mini-game") são extraídas.
'
' Como no site, cada partida fica fixa na sua posição da grade. Quando ela some
' da lista (terminou), continua na tela com o resultado até uma partida nova
' ocupar o lugar.

sub init()
    m.top.functionName = "watchGames"
end sub

sub watchGames()
    wake = CreateObject("roMessagePort")
    m.top.observeField("channel", wake)

    m.port = CreateObject("roMessagePort")
    m.transfer = CreateObject("roUrlTransfer")
    m.transfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
    m.transfer.InitClientCertificates()
    m.transfer.EnableEncodings(true)
    m.transfer.SetMessagePort(m.port)

    m.tileRe = CreateObject("roRegex", "<a href=""[^""]*"" class=""mini-game[^""]*"" data-live=""(\w+)"" data-state=""([^""]+)"">(.*?)</a>", "s")
    m.userRe = CreateObject("roRegex", "mini-game__user--(white|black)"">(.*?)<span class=""rating"">([^<]*)</span>", "s")
    m.clockRe = CreateObject("roRegex", "mini-game__clock--(white|black)"" data-time=""(\d+)""", "")
    m.tagRe = CreateObject("roRegex", "<[^>]+>", "")

    ' Consulta do resultado final das partidas que acabaram
    m.finalPort = CreateObject("roMessagePort")
    m.finalTransfer = CreateObject("roUrlTransfer")
    m.finalTransfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
    m.finalTransfer.InitClientCertificates()
    m.finalTransfer.EnableEncodings(true)
    m.finalTransfer.AddHeader("Accept", "application/vnd.lidraughts.v1+json")
    m.finalTransfer.SetMessagePort(m.finalPort)

    m.slots = []
    m.slotsChannel = ""
    m.maxSlots = 15

    while true
        channel = m.top.channel
        if channel <> "" then
            if channel <> m.slotsChannel then
                m.slots = []
                m.slotsChannel = channel
            end if
            list = fetchGames(channel)
            ' Ignora a resposta se o canal mudou durante o download
            if channel = m.top.channel then
                if list = invalid then
                    m.top.error = "Sem resposta do lidraughts — tentando de novo"
                else
                    updateSlots(list)
                    m.top.games = { channel: channel, list: m.slots }
                end if
            end if
            wait(1500, wake)
        else
            wait(0, wake)
        end if
    end while
end sub

function fetchGames(channel as string) as dynamic
    m.transfer.SetUrl("https://lidraughts.org/games/" + channel)
    if not m.transfer.AsyncGetToString() then return invalid
    msg = wait(10000, m.port)
    if type(msg) <> "roUrlEvent" then
        m.transfer.AsyncCancel()
        return invalid
    end if
    if msg.GetResponseCode() <> 200 then return invalid

    list = []
    for each tile in m.tileRe.MatchAll(msg.GetString())
        ' data-state = "FEN|10x10|orientação|último lance"
        state = tile[2].Split("|")
        if state.Count() >= 3 then
            game = {
                id: tile[1],
                fen: state[0],
                size: Int(Val(state[1])),
                orientation: state[2],
                lastMove: "",
                turn: turnFromFen(state[0]),
                white: "?",
                black: "?",
                clockWhite: -1,
                clockBlack: -1
            }
            if state.Count() >= 4 then game.lastMove = state[3]
            for each u in m.userRe.MatchAll(tile[3])
                name = translateName(cleanText(u[2]))
                if u[3] <> "" then name = name + "  " + u[3]
                game[u[1]] = name
            end for
            for each c in m.clockRe.MatchAll(tile[3])
                game["clock" + c[1]] = Int(Val(c[2]))
            end for
            list.Push(game)
        end if
    end for
    return list
end function

sub updateSlots(live as object)
    byId = {}
    for each g in live
        byId[g.id] = g
    end for

    ' Partidas já na grade: atualiza ou marca como encerrada
    shown = {}
    clock = CreateObject("roDateTime")
    for i = 0 to m.slots.Count() - 1
        slot = m.slots[i]
        shown[slot.id] = true
        if byId.DoesExist(slot.id) then
            m.slots[i] = byId[slot.id]
        else if slot.finished <> true then
            finishGame(slot)
            slot.finishedAt = clock.AsSeconds()
        end if
    end for

    ' Partidas novas: ocupam um lugar vazio ou o da encerrada há mais tempo
    for each g in live
        if not shown.DoesExist(g.id) then
            if m.slots.Count() < m.maxSlots then
                m.slots.Push(g)
            else
                oldest = -1
                for i = 0 to m.slots.Count() - 1
                    if m.slots[i].finished = true then
                        if oldest < 0 or m.slots[i].finishedAt < m.slots[oldest].finishedAt then oldest = i
                    end if
                end for
                if oldest >= 0 then m.slots[oldest] = g
            end if
        end if
    end for
end sub

' Busca a posição final e o resultado de uma partida que saiu da lista
sub finishGame(slot as object)
    slot.finished = true
    slot.result = "Encerrada"
    color = "white"
    if slot.orientation = "black" then color = "black"
    m.finalTransfer.SetUrl("https://lidraughts.org/" + slot.id + "/" + color)
    if not m.finalTransfer.AsyncGetToString() then return
    msg = wait(8000, m.finalPort)
    if type(msg) <> "roUrlEvent" then
        m.finalTransfer.AsyncCancel()
        return
    end if
    if msg.GetResponseCode() <> 200 then return
    data = ParseJson(msg.GetString())
    if data = invalid or data.game = invalid then return

    s = buildState(data)
    if isPlaying(s.status) then
        ' Ainda em andamento (só saiu da lista do canal)
        slot.result = "Fora da lista"
    else
        slot.result = resultText(s.status, s.winner)
    end if
    slot.fen = s.fen
    slot.lastMove = s.lastMove
    slot.turn = s.turn
    if s.clockWhite >= 0 then slot.clockWhite = s.clockWhite
    if s.clockBlack >= 0 then slot.clockBlack = s.clockBlack
end sub

function cleanText(html as string) as string
    text = m.tagRe.ReplaceAll(html, "")
    text = text.Replace("&nbsp;", " ").Replace("&amp;", "&").Replace("&#39;", "'").Replace("&quot;", """")
    return text.Trim()
end function
