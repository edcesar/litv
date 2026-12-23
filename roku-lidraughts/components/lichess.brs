' Funções do lichess compartilhadas entre os componentes de xadrez.

' "GM Dybamo  2697", "Stockfish nível 3", "Anônimo"
function liPlayerName(players as dynamic, color as string) as string
    if players = invalid or players[color] = invalid then return "?"
    p = players[color]
    name = "Anônimo"
    if p.user <> invalid then
        name = p.user.name
        if p.user.title <> invalid and p.user.title <> "" then name = p.user.title + " " + name
    else if p.aiLevel <> invalid then
        name = "Stockfish nível " + p.aiLevel.ToStr()
    else if p.name <> invalid then
        name = p.name
    end if
    if p.rating <> invalid then name = name + "  " + p.rating.ToStr()
    return name
end function

' Agora, em milissegundos desde 1970 (para comparar com lastMoveAt do lichess)
function nowMs() as double
    dt = CreateObject("roDateTime")
    return dt.AsSeconds() * 1000# + dt.GetMilliseconds()
end function

' Lado a jogar numa FEN de xadrez ("... w ..." / "... b ...")
function liTurn(fen as string) as string
    parts = fen.Split(" ")
    if parts.Count() > 1 and parts[1] = "b" then return "black"
    return "white"
end function
