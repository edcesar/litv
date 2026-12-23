sub init()
    m.background = m.top.findNode("background")
    m.highlights = m.top.findNode("highlights")
    m.pieces = m.top.findNode("pieces")
    m.prevId = ""
    m.prevFen = ""

    ' Animação da peça que acabou de mexer
    m.animClock = CreateObject("roTimespan")
    m.animTimer = CreateObject("roSGNode", "Timer")
    m.animTimer.duration = 0.016
    m.animTimer.repeat = true
    m.animTimer.observeField("fire", "stepAnimation")
    m.top.appendChild(m.animTimer)
end sub

sub draw()
    p = m.top.position
    if p = invalid or p.fen = invalid then return
    n = p.size
    if n <> 8 then n = 10
    boardSize = m.top.boardSize
    sq = boardSize / n
    flipped = p.flipped = true

    m.background.width = boardSize
    m.background.height = boardSize
    m.background.uri = "pkg:/images/board_" + n.ToStr() + ".png"

    ' Destaque do último lance (reaproveita os retângulos já criados)
    used = 0
    lastMove = ""
    if p.lastMove <> invalid then lastMove = p.lastMove
    for each s in lastMoveSquares(lastMove)
        if s >= 1 and s <= n * n \ 2 then
            rect = poolNode(m.highlights, used, "Rectangle")
            rc = squareRowCol(s, n, flipped)
            rect.width = sq
            rect.height = sq
            rect.color = "0x9AA33CFF"
            rect.translation = [rc[1] * sq, rc[0] * sq]
            rect.visible = true
            used = used + 1
        end if
    end for
    hideFrom(m.highlights, used)

    ' Peças
    pieceSize = sq * 0.86
    margin = (sq - pieceSize) / 2
    pieces = parseFen(p.fen, n * n \ 2)
    posterBySquare = {}
    used = 0
    for s = 1 to n * n \ 2
        if pieces[s] <> "" then
            poster = poolNode(m.pieces, used, "Poster")
            rc = squareRowCol(s, n, flipped)
            poster.uri = "pkg:/images/piece_" + pieces[s] + ".png"
            poster.width = pieceSize
            poster.height = pieceSize
            poster.translation = [rc[1] * sq + margin, rc[0] * sq + margin]
            poster.visible = true
            posterBySquare[s.ToStr()] = poster
            used = used + 1
        end if
    end for
    hideFrom(m.pieces, used)

    ' Desliza a peça do lance novo (só quando é a mesma partida e a posição mudou)
    m.animTimer.control = "stop"
    path = lastMoveSquares(lastMove)
    id = ""
    if p.id <> invalid then id = p.id
    if p.animate = true and id <> "" and id = m.prevId and p.fen <> m.prevFen and path.Count() >= 2 then
        dest = path[path.Count() - 1]
        poster = posterBySquare[dest.ToStr()]
        if poster <> invalid then
            from = squareRowCol(path[0], n, flipped)
            m.animPoster = poster
            m.animFrom = [from[1] * sq + margin, from[0] * sq + margin]
            m.animTo = poster.translation
            poster.translation = m.animFrom
            m.animClock.Mark()
            m.animTimer.control = "start"
        end if
    end if
    m.prevId = id
    m.prevFen = p.fen
end sub

sub stepAnimation()
    duration = 220.0
    t = m.animClock.TotalMilliseconds() / duration
    if t >= 1 then
        m.animPoster.translation = m.animTo
        m.animTimer.control = "stop"
        return
    end if
    t = 1 - (1 - t) * (1 - t) ' desacelera no fim
    m.animPoster.translation = [m.animFrom[0] + (m.animTo[0] - m.animFrom[0]) * t, m.animFrom[1] + (m.animTo[1] - m.animFrom[1]) * t]
end sub

function poolNode(parent as object, index as integer, nodeType as string) as object
    if index < parent.getChildCount() then return parent.getChild(index)
    return parent.createChild(nodeType)
end function

sub hideFrom(parent as object, index as integer)
    for i = index to parent.getChildCount() - 1
        parent.getChild(i).visible = false
    end for
end sub
