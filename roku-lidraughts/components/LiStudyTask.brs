' A API do lichess não tem a lista de estudos populares (a página fica atrás de
' uma proteção anti-robô), então os estudos vêm por autor (/api/study/by/<autor>).
' O conteúdo vem em PGN (/api/study/<id>.pgn): um "jogo" por capítulo, com
' comentários { }, setas [%cal Ge2e4] e círculos [%csl Ge4].

sub init()
    m.top.functionName = "serve"
end sub

sub serve()
    port = CreateObject("roMessagePort")
    m.top.observeField("request", port)
    m.transferPort = CreateObject("roMessagePort")
    m.cacheId = ""
    m.chapters = []
    m.tokenRe = CreateObject("roRegex", "\{[^}]*\}|\(|\)|\$\d+|\d+\.+|1-0|0-1|1/2-1/2|\*|[^\s(){}$]+", "s")
    m.headerRe = CreateObject("roRegex", "^\[(\w+) ""(.*)""\]\s*$", "m")
    m.calRe = CreateObject("roRegex", "\[%cal ([^\]]*)\]", "")
    m.cslRe = CreateObject("roRegex", "\[%csl ([^\]]*)\]", "")
    m.commandRe = CreateObject("roRegex", "\[%[^\]]*\]", "")
    m.splitRe = CreateObject("roRegex", "\n\s*\n(?=\[Event )", "")
    m.roundRe = CreateObject("roRegex", "^(Round|Game|Board) \d+", "")

    while true
        wait(0, port)
        req = m.top.request
        result = { kind: req.kind, tag: req.tag, ok: false }
        if req.kind = "list" then
            data = loadList(req.user)
        else if req.kind = "study" then
            data = loadStudy(req.id)
        else
            data = loadChapter(req.id, req.index)
        end if
        if data <> invalid then
            result.ok = true
            result.data = data
        end if
        m.top.response = result
    end while
end sub

function fetchText(url as string, accept as string, timeout = 20000 as integer) as dynamic
    transfer = CreateObject("roUrlTransfer")
    transfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
    transfer.InitClientCertificates()
    transfer.EnableEncodings(true)
    transfer.AddHeader("Accept", accept)
    transfer.SetMessagePort(m.transferPort)
    transfer.SetUrl(url)
    if not transfer.AsyncGetToString() then return invalid
    msg = wait(timeout, m.transferPort)
    if type(msg) <> "roUrlEvent" then
        transfer.AsyncCancel()
        return invalid
    end if
    if msg.GetResponseCode() <> 200 then return invalid
    return msg.GetString()
end function

' Estudos do autor (sem as rodadas de torneio transmitidas). A API entrega a
' lista devagar (até ~25 s para autores com centenas de estudos).
function loadList(user as string) as dynamic
    text = fetchText("https://lichess.org/api/study/by/" + user, "application/x-ndjson", 90000)
    if text = invalid then return invalid
    list = []
    for each line in text.Split(Chr(10))
        if line.Trim() <> "" then
            d = ParseJson(line)
            if d <> invalid and d.id <> invalid and not m.roundRe.IsMatch(d.name) then
                list.Push({ id: d.id, name: stripSymbols(d.name), updatedAt: d.updatedAt })
            end if
        end if
    end for
    return { user: user, list: list }
end function

' Baixa o PGN e separa os capítulos
function loadStudy(id as string) as dynamic
    text = fetchText("https://lichess.org/api/study/" + id + ".pgn", "application/x-chess-pgn")
    if text = invalid then return invalid
    text = text.Replace(Chr(13), "")
    m.cacheId = id
    m.chapters = m.splitRe.Split(text.Trim())
    names = []
    for each chapter in m.chapters
        headers = parseHeaders(chapter)
        name = ""
        if headers.ChapterName <> invalid then name = stripSymbols(headers.ChapterName)
        names.Push(name)
    end for
    studyName = ""
    if m.chapters.Count() > 0 then
        headers = parseHeaders(m.chapters[0])
        if headers.StudyName <> invalid then studyName = stripSymbols(headers.StudyName)
    end if
    return { id: id, name: studyName, chapters: names }
end function

function parseHeaders(chapter as string) as object
    headers = {}
    blank = chapter.Instr(Chr(10) + Chr(10))
    part = chapter
    if blank >= 0 then part = Left(chapter, blank)
    for each h in m.headerRe.MatchAll(part)
        headers[h[1]] = h[2].Replace("\""", """")
    end for
    return headers
end function

' Linha principal do capítulo: [{ ply, san, uci, fen, comment, shapes }]
function loadChapter(id as string, index as integer) as dynamic
    if id <> m.cacheId then
        if loadStudy(id) = invalid then return invalid
    end if
    if index < 0 or index >= m.chapters.Count() then return invalid
    chapter = m.chapters[index]
    headers = parseHeaders(chapter)
    startFen = chessStartFen()
    if headers.FEN <> invalid then startFen = headers.FEN
    orientation = "white"
    if headers.Orientation <> invalid then orientation = headers.Orientation

    blank = chapter.Instr(Chr(10) + Chr(10))
    movetext = ""
    if blank >= 0 then movetext = chapter.Mid(blank + 2)

    ps = chessParseFen(startFen)
    nodes = [{ ply: 0, san: "", uci: "", fen: chessToFen(ps), comment: "", shapes: [], capture: false }]
    depth = 0
    ply = 0
    stopped = false
    for each match in m.tokenRe.MatchAll(movetext)
        tok = match[0]
        first = Left(tok, 1)
        if tok = "(" then
            depth = depth + 1
        else if tok = ")" then
            depth = depth - 1
        else if depth > 0 or stopped then
            ' variante ou lance que não deu para ler: ignora
        else if first = "{" then
            addComment(nodes[nodes.Count() - 1], Mid(tok, 2, Len(tok) - 2))
        else if first = "$" or tok = "*" or tok = "1-0" or tok = "0-1" or tok = "1/2-1/2" then
        else if first >= "0" and first <= "9" and tok.Instr(".") >= 0 then
        else
            mv = chessSanMove(ps, tok)
            if mv = invalid then
                stopped = true
            else
                ps = chessApply(ps, mv)
                ply = ply + 1
                san = tok.Replace("!", "").Replace("?", "")
                nodes.Push({ ply: ply, san: san, uci: chessMoveUci(mv), fen: chessToFen(ps), comment: "", shapes: [], capture: ps.captured = true })
            end if
        end if
    end for
    name = ""
    if headers.ChapterName <> invalid then name = stripSymbols(headers.ChapterName)
    return { id: id, index: index, name: name, orientation: orientation, nodes: nodes }
end function

' Texto do comentário (sem os comandos [%...]) e as setas/círculos do autor
sub addComment(node as object, text as string)
    for each c in m.calRe.MatchAll(text)
        for each item in c[1].Split(",")
            item = item.Trim()
            if Len(item) >= 5 then node.shapes.Push({ brush: Left(item, 1), orig: Mid(item, 2, 2), dest: Mid(item, 4, 2) })
        end for
    end for
    for each c in m.cslRe.MatchAll(text)
        for each item in c[1].Split(",")
            item = item.Trim()
            if Len(item) >= 3 then node.shapes.Push({ brush: Left(item, 1), orig: Mid(item, 2, 2) })
        end for
    end for
    clean = stripSymbols(m.commandRe.ReplaceAll(text, "")).Trim()
    if clean = "" then return
    if node.comment <> "" then node.comment = node.comment + Chr(10) + Chr(10)
    node.comment = node.comment + clean
end sub
