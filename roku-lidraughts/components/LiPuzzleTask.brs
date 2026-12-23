' /api/puzzle/next, /api/puzzle/<id> e /api/streak devolvem o problema com a
' partida de origem (PGN até o último lance do adversário) e a solução em UCI.

sub init()
    m.top.functionName = "loadPuzzle"
end sub

sub loadPuzzle()
    req = m.top.request
    result = { ok: false, tag: req.tag }

    port = CreateObject("roMessagePort")
    transfer = CreateObject("roUrlTransfer")
    transfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
    transfer.InitClientCertificates()
    transfer.EnableEncodings(true)
    transfer.AddHeader("Accept", "application/json")
    transfer.SetMessagePort(port)
    transfer.SetUrl(req.url)

    d = invalid
    if transfer.AsyncGetToString() then
        msg = wait(15000, port)
        if type(msg) <> "roUrlEvent" then
            transfer.AsyncCancel()
        else if msg.GetResponseCode() = 200 then
            d = ParseJson(msg.GetString())
        end if
    end if
    if d = invalid or d.puzzle = invalid or d.game = invalid then
        m.top.response = result
        return
    end if

    p = d.puzzle
    sans = []
    if d.game.pgn <> invalid then sans = d.game.pgn.Split(" ")
    steps = chessReplay(chessStartFen(), sans)
    last = steps[steps.Count() - 1]
    fen = last.fen
    prevFen = fen
    lastMove = last.uci
    if steps.Count() > 1 then prevFen = steps[steps.Count() - 2].fen

    ' Confere com a posição oficial do problema, quando vier
    if p.fen <> invalid and p.fen.Split(" ")[0] <> fen.Split(" ")[0] then
        fen = p.fen
        prevFen = p.fen
        if p.lastMove <> invalid then lastMove = p.lastMove
    end if

    result.ok = true
    result.puzzle = p
    result.fen = fen
    result.prevFen = prevFen
    result.lastMove = lastMove
    result.lastCapture = last.capture = true
    result.white = liPlayerName(liPlayers(d.game.players), "white")
    result.black = liPlayerName(liPlayers(d.game.players), "black")
    if d.streak <> invalid then result.streak = d.streak.Split(" ")
    m.top.response = result
end sub

' players do problema vem como lista [{ name, color, rating }]
function liPlayers(list as dynamic) as object
    players = {}
    if list = invalid then return players
    for each p in list
        if p.color <> invalid then players[p.color] = { user: { name: p.name, title: p.title }, rating: p.rating }
    end for
    return players
end function
