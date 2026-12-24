' Acompanha uma partida do lichess. A fonte mais rápida é a lista do canal da
' Lichess TV de onde a partida foi aberta (/api/tv/<canal>, ~1 s atrás do site,
' com todos os lances). A exportação (/game/export/<id>) fica em cache por ~10 s,
' então só é usada quando a partida sai da lista (por exemplo, quando termina).

sub init()
    m.top.functionName = "watchGame"
end sub

sub watchGame()
    wake = CreateObject("roMessagePort")
    m.top.observeField("gameRef", wake)

    port = CreateObject("roMessagePort")
    transfer = CreateObject("roUrlTransfer")
    transfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
    transfer.InitClientCertificates()
    transfer.EnableEncodings(true)
    transfer.SetMessagePort(port)

    ' Histórico já calculado (só os lances novos são aplicados a cada consulta)
    m.cacheId = ""
    m.cacheSans = 0
    m.cacheSteps = []
    m.cachePos = invalid
    m.listRef = ""
    m.listMisses = 0

    while true
        ref = m.top.gameRef
        finished = false
        failed = false
        if ref <> invalid and ref.id <> invalid and ref.id <> "" then
            state = fetchGame(transfer, port, ref)
            current = m.top.gameRef
            if current <> invalid and current.id = ref.id then
                if state = invalid then
                    failed = true
                    m.top.error = "Sem resposta do lichess — tentando de novo"
                else
                    m.top.game = state
                    finished = not isPlaying(state.status)
                end if
            end if
        else
            finished = true
        end if

        if finished then
            wait(0, wake)
        else if failed then
            wait(3000, wake)
        else
            wait(150, wake)
        end if
    end while
end sub

function fetchGame(transfer as object, port as object, ref as object) as dynamic
    if m.listRef <> ref.id then
        m.listRef = ref.id
        m.listMisses = 0
    end if

    ' Lista do canal; depois de duas consultas sem a partida, usa a exportação
    d = invalid
    if ref.channel <> invalid and ref.channel <> "" and m.listMisses < 2 then
        text = fetchText(transfer, port, "https://lichess.org/api/tv/" + ref.channel + "?nb=30&moves=true&lastFen=true&clocks=true&opening=true", "application/x-ndjson")
        if text <> invalid then
            q = Chr(34)
            key = q + "id" + q + ":" + q + ref.id + q
            for each line in text.Split(Chr(10))
                if line.Instr(key) >= 0 then d = ParseJson(line)
            end for
            if d = invalid then m.listMisses = m.listMisses + 1 else m.listMisses = 0
        end if
    end if
    if d = invalid then
        text = fetchText(transfer, port, "https://lichess.org/game/export/" + ref.id + "?moves=true&clocks=true&lastFen=true&opening=true", "application/json")
        if text <> invalid then d = ParseJson(text)
    end if
    if d = invalid or d.id = invalid then return invalid

    status = "started"
    if d.status <> invalid then status = d.status
    if status = "created" then status = "started"
    state = {
        id: d.id,
        fen: "",
        lastMove: "",
        turn: "white",
        orientation: "white",
        size: 8,
        status: status,
        winner: "",
        clockRunning: false,
        clockWhite: -1,
        clockBlack: -1,
        white: liPlayer(d.players, "white"),
        black: liPlayer(d.players, "black"),
        check: ""
    }
    if ref.color = "black" then state.orientation = "black"
    if d.winner <> invalid then state.winner = d.winner
    if d.lastMove <> invalid then state.lastMove = d.lastMove

    ' Histórico
    sans = []
    if d.moves <> invalid and d.moves <> "" then sans = d.moves.Split(" ")
    startFen = chessStartFen()
    if d.initialFen <> invalid then startFen = d.initialFen
    if m.cacheId <> d.id or sans.Count() < m.cacheSans then
        m.cacheId = d.id
        m.cacheSans = 0
        m.cachePos = chessParseFen(startFen)
        m.cacheSteps = [{ ply: 0, san: "", uci: "", fen: chessToFen(m.cachePos) }]
    end if
    for i = m.cacheSans to sans.Count() - 1
        mv = chessSanMove(m.cachePos, sans[i])
        if mv = invalid then exit for
        m.cachePos = chessApply(m.cachePos, mv)
        m.cacheSteps.Push({ ply: i + 1, san: sans[i], uci: chessMoveUci(mv), fen: chessToFen(m.cachePos) })
        m.cacheSans = i + 1
    end for
    steps = []
    steps.Append(m.cacheSteps)
    livePos = m.cachePos

    ' Lance que ainda não está na lista: o lastMove leva à lastFen
    if d.lastFen <> invalid and boardPart(d.lastFen) <> boardPart(chessToFen(m.cachePos)) and state.lastMove <> "" then
        mv = chessUciMove(m.cachePos, state.lastMove)
        if mv <> invalid then
            nextPos = chessApply(m.cachePos, mv)
            if boardPart(chessToFen(nextPos)) = boardPart(d.lastFen) then
                steps.Push({ ply: steps.Count(), san: chessMoveSan(m.cachePos, mv), uci: state.lastMove, fen: chessToFen(nextPos) })
                livePos = nextPos
            end if
        end if
    end if
    ' Ainda faltam lances na lista: a posição atual entra como "lance mais recente"
    if d.lastFen <> invalid and boardPart(d.lastFen) <> boardPart(steps[steps.Count() - 1].fen) then
        steps.Push({ ply: steps[steps.Count() - 1].ply + 1, san: "", uci: state.lastMove, fen: d.lastFen, pending: true })
    end if
    state.steps = steps
    state.fen = steps[steps.Count() - 1].fen
    if d.lastFen <> invalid then state.fen = d.lastFen
    state.turn = liTurn(state.fen)
    if livePos <> invalid and boardPart(chessToFen(livePos)) = boardPart(state.fen) and chessInCheck(livePos) then
        k = chessKing(livePos, livePos.turn)
        if k >= 0 then state.check = chessSquareName(k)
    end if

    ' Relógios: último valor de cada lado, descontado o tempo desde o último lance
    clocks = d.clocks
    if clocks <> invalid and clocks.Count() >= 2 then
        last = clocks.Count() - 1
        if last mod 2 = 0 then
            state.clockWhite = clocks[last] / 100
            state.clockBlack = clocks[last - 1] / 100
        else
            state.clockBlack = clocks[last] / 100
            state.clockWhite = clocks[last - 1] / 100
        end if
        state.clockRunning = status = "started"
        if state.clockRunning and d.lastMoveAt <> invalid then
            elapsed = (nowMs() - d.lastMoveAt) / 1000
            if elapsed > 0 then state["clock" + state.turn] = state["clock" + state.turn] - elapsed
        end if
    else if d.clock <> invalid then
        state.clockWhite = d.clock.initial
        state.clockBlack = d.clock.initial
    end if

    state.description = liDescription(d)
    state.statusLabel = liStatus(state)
    return state
end function

function fetchText(transfer as object, port as object, url as string, accept as string) as dynamic
    transfer.SetHeaders({ Accept: accept })
    transfer.SetUrl(url)
    if not transfer.AsyncGetToString() then return invalid
    msg = wait(10000, port)
    if type(msg) <> "roUrlEvent" then
        transfer.AsyncCancel()
        return invalid
    end if
    if msg.GetResponseCode() <> 200 then return invalid
    return msg.GetString()
end function

function boardPart(fen as string) as string
    return fen.Split(" ")[0]
end function

function liPlayer(players as dynamic, color as string) as object
    info = { name: "?", rating: "" }
    if players = invalid or players[color] = invalid then return info
    p = players[color]
    info.name = "Anônimo"
    if p.user <> invalid then
        info.name = p.user.name
        if p.user.title <> invalid then info.name = p.user.title + " " + info.name
    else if p.aiLevel <> invalid then
        info.name = "Stockfish nível " + p.aiLevel.ToStr()
    end if
    if p.rating <> invalid then info.rating = p.rating.ToStr()
    return info
end function

function liDescription(d as object) as string
    speeds = { ultraBullet: "UltraBullet", bullet: "Bullet", blitz: "Blitz", rapid: "Rápida", classical: "Clássica", correspondence: "Por correspondência" }
    variants = { chess960: "Chess960", fromPosition: "Posição personalizada", crazyhouse: "Crazyhouse", antichess: "Antichess", atomic: "Atômico", horde: "Horda", kingOfTheHill: "Rei da colina", racingKings: "Corrida de reis", threeCheck: "Três xeques" }
    parts = []
    if d.speed <> invalid and speeds.DoesExist(d.speed) then parts.Push(speeds[d.speed])
    if d.clock <> invalid then parts.Push((d.clock.initial \ 60).ToStr() + "+" + d.clock.increment.ToStr())
    if d.variant <> invalid and variants.DoesExist(d.variant) then parts.Push(variants[d.variant])
    if d.rated = true then parts.Push("Valendo rating") else parts.Push("Amistosa")
    return parts.Join("  ·  ")
end function

function liStatus(s as object) as string
    if isPlaying(s.status) then
        text = "Ao vivo · vez das brancas"
        if s.turn = "black" then text = "Ao vivo · vez das pretas"
        if s.check <> "" then text = text + " · xeque!"
        return text
    end if
    reasons = {
        mate: "Xeque-mate", resign: "Desistência", stalemate: "Afogamento", timeout: "Abandonou a partida",
        draw: "Empate", outoftime: "Tempo esgotado", cheat: "Trapaça detectada", noStart: "Partida não começou",
        aborted: "Partida cancelada", variantEnd: "Fim da variante", unknownFinish: "Partida encerrada"
    }
    text = "Partida encerrada"
    if reasons.DoesExist(s.status) then text = reasons[s.status]
    if s.winner = "white" then text = text + " · brancas vencem"
    if s.winner = "black" then text = text + " · pretas vencem"
    return text
end function
