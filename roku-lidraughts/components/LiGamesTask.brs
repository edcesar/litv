' A Lichess TV lista as melhores partidas em andamento de cada canal
' (/api/tv/<canal>, uma partida por linha), com a posição atual (lastFen) e os
' relógios de cada lance. Como no site, cada partida fica fixa na sua posição
' da grade; quando ela sai da lista (terminou), continua na tela com o
' resultado até uma partida nova ocupar o lugar.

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
    m.transfer.AddHeader("Accept", "application/x-ndjson")
    m.transfer.SetMessagePort(m.port)

    ' Consulta do resultado final das partidas que acabaram
    m.finalPort = CreateObject("roMessagePort")
    m.finalTransfer = CreateObject("roUrlTransfer")
    m.finalTransfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
    m.finalTransfer.InitClientCertificates()
    m.finalTransfer.EnableEncodings(true)
    m.finalTransfer.AddHeader("Accept", "application/json")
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
            wait(2000, wake)
        else
            wait(0, wake)
        end if
    end while
end sub

function fetchGames(channel as string) as dynamic
    m.transfer.SetUrl("https://lichess.org/api/tv/" + channel + "?nb=15&moves=false&lastFen=true&clocks=true&opening=false")
    if not m.transfer.AsyncGetToString() then return invalid
    msg = wait(10000, m.port)
    if type(msg) <> "roUrlEvent" then
        m.transfer.AsyncCancel()
        return invalid
    end if
    if msg.GetResponseCode() <> 200 then return invalid

    list = []
    for each line in msg.GetString().Split(Chr(10))
        if line.Trim() <> "" then
            d = ParseJson(line)
            if d <> invalid and d.id <> invalid and d.lastFen <> invalid then list.Push(liveGame(d))
        end if
    end for
    return list
end function

' Partida da lista -> dados da miniatura (relógios já descontados até agora)
function liveGame(d as object) as object
    game = {
        id: d.id,
        fen: d.lastFen,
        size: 8,
        orientation: "white",
        lastMove: "",
        turn: "white",
        white: liPlayerName(d.players, "white"),
        black: liPlayerName(d.players, "black"),
        clockWhite: -1,
        clockBlack: -1
    }
    if d.lastMove <> invalid then game.lastMove = d.lastMove
    parts = d.lastFen.Split(" ")
    if parts.Count() > 1 and parts[1] = "b" then game.turn = "black"
    clocks = d.clocks
    if clocks <> invalid and clocks.Count() >= 2 then
        last = clocks.Count() - 1
        if last mod 2 = 0 then
            game.clockWhite = clocks[last] / 100
            game.clockBlack = clocks[last - 1] / 100
        else
            game.clockBlack = clocks[last] / 100
            game.clockWhite = clocks[last - 1] / 100
        end if
        if d.lastMoveAt <> invalid and d.status = "started" then
            elapsed = (nowMs() - d.lastMoveAt) / 1000
            if elapsed > 0 then game["clock" + game.turn] = game["clock" + game.turn] - elapsed
        end if
    else if d.clock <> invalid then
        game.clockWhite = d.clock.initial
        game.clockBlack = d.clock.initial
    end if
    return game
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
    m.finalTransfer.SetUrl("https://lichess.org/game/export/" + slot.id + "?moves=false&lastFen=true&clocks=false&opening=false")
    if not m.finalTransfer.AsyncGetToString() then return
    msg = wait(8000, m.finalPort)
    if type(msg) <> "roUrlEvent" then
        m.finalTransfer.AsyncCancel()
        return
    end if
    if msg.GetResponseCode() <> 200 then return
    d = ParseJson(msg.GetString())
    if d = invalid then return

    status = ""
    if d.status <> invalid then status = d.status
    winner = ""
    if d.winner <> invalid then winner = d.winner
    if status = "started" or status = "created" then
        ' Ainda em andamento (só saiu da lista do canal)
        slot.result = "Fora da lista"
    else
        slot.result = resultText(status, winner)
    end if
    if d.lastFen <> invalid then slot.fen = d.lastFen
    if d.lastMove <> invalid then slot.lastMove = d.lastMove
end sub
