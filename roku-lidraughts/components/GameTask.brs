' A página de uma partida devolve os mesmos dados que o site usa no tabuleiro
' quando pedida com o Accept do app do lidraughts.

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
    transfer.AddHeader("Accept", "application/vnd.lidraughts.v1+json")
    transfer.SetMessagePort(port)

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
                    m.top.error = "Sem resposta do lidraughts — tentando de novo"
                else
                    m.top.game = state
                    finished = not isPlaying(state.status)
                end if
            end if
        else
            finished = true
        end if

        ' Partida encerrada (ou nenhuma): espera até escolherem outra.
        ' Em andamento: pergunta de novo logo em seguida (cada consulta leva ~1 s),
        ' com uma folga maior se o site não respondeu.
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
    color = "white"
    if ref.color = "black" then color = "black"
    transfer.SetUrl("https://lidraughts.org/" + ref.id + "/" + color)
    if not transfer.AsyncGetToString() then return invalid
    msg = wait(10000, port)
    if type(msg) <> "roUrlEvent" then
        transfer.AsyncCancel()
        return invalid
    end if
    if msg.GetResponseCode() <> 200 then return invalid

    data = ParseJson(msg.GetString())
    if data = invalid or data.game = invalid then return invalid
    state = buildState(data)

    ' Histórico de lances: posição, notação e casas de cada lance.
    ' Nas capturas múltiplas o site também manda cada salto intermediário com o
    ' mesmo número de lance; fica só o primeiro registro de cada número.
    state.steps = []
    if data.steps <> invalid then
        lastPly = -1
        for each entry in data.steps
            if entry.ply <> lastPly then
                item = { ply: entry.ply, fen: entry.fen, uci: "", san: "" }
                if entry.uci <> invalid then item.uci = entry.uci
                if entry.san <> invalid then item.san = entry.san
                state.steps.Push(item)
                lastPly = entry.ply
            end if
        end for
    end if
    return state
end function
