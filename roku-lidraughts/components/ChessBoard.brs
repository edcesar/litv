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

' Casa "e4" -> [linha, coluna] na tela
function cellOf(name as string, flipped as boolean) as dynamic
    if Len(name) < 2 then return invalid
    col = Asc(LCase(Left(name, 1))) - Asc("a")
    row = 8 - Int(Val(Mid(name, 2, 1)))
    if col < 0 or col > 7 or row < 0 or row > 7 then return invalid
    if flipped then
        row = 7 - row
        col = 7 - col
    end if
    return [row, col]
end function

sub draw()
    p = m.top.position
    if p = invalid or p.fen = invalid then return
    size = m.top.boardSize
    sq = size / 8
    flipped = p.flipped = true
    m.background.width = size
    m.background.height = size

    ' Último lance e xeque
    used = 0
    lastMove = ""
    if p.lastMove <> invalid then lastMove = p.lastMove
    marks = []
    if Len(lastMove) >= 4 then
        marks.Push({ cell: cellOf(Left(lastMove, 2), flipped), color: "0x9BC70068" })
        marks.Push({ cell: cellOf(Mid(lastMove, 3, 2), flipped), color: "0x9BC70068" })
    end if
    if p.check <> invalid and p.check <> "" then marks.Push({ cell: cellOf(p.check, flipped), color: "0xE0303099" })
    for each mark in marks
        if mark.cell <> invalid then
            rect = poolNode(m.highlights, used, "Rectangle")
            rect.width = sq
            rect.height = sq
            rect.color = mark.color
            rect.translation = [mark.cell[1] * sq, mark.cell[0] * sq]
            rect.visible = true
            used = used + 1
        end if
    end for
    hideFrom(m.highlights, used)

    ' Peças (só a primeira parte da FEN)
    rows = p.fen.Split(" ")[0].Split("/")
    posterByCell = {}
    used = 0
    for r = 0 to 7
        file = 0
        row = ""
        if r < rows.Count() then row = rows[r]
        for i = 1 to Len(row)
            c = Mid(row, i, 1)
            if c >= "1" and c <= "8" then
                file = file + Int(Val(c))
            else if file < 8 then
                color = "b"
                if UCase(c) = c then color = "w"
                rr = r
                cc = file
                if flipped then
                    rr = 7 - r
                    cc = 7 - file
                end if
                poster = poolNode(m.pieces, used, "Poster")
                poster.uri = "pkg:/images/chess/" + color + LCase(c) + ".png"
                poster.width = sq
                poster.height = sq
                poster.translation = [cc * sq, rr * sq]
                poster.visible = true
                posterByCell[rr.ToStr() + "," + cc.ToStr()] = poster
                used = used + 1
                file = file + 1
            end if
        end for
    end for
    hideFrom(m.pieces, used)

    ' Desliza a peça do lance novo (mesma partida e posição mudou)
    m.animTimer.control = "stop"
    id = ""
    if p.id <> invalid then id = p.id
    if p.animate = true and id <> "" and id = m.prevId and p.fen <> m.prevFen and Len(lastMove) >= 4 then
        from = cellOf(Left(lastMove, 2), flipped)
        dest = cellOf(Mid(lastMove, 3, 2), flipped)
        poster = invalid
        if dest <> invalid then poster = posterByCell[dest[0].ToStr() + "," + dest[1].ToStr()]
        ' roque do Chess960 ("e1h1"): o rei não fica na casa da torre
        if poster = invalid or from = invalid then
            m.prevId = id
            m.prevFen = p.fen
            return
        end if
        m.animPoster = poster
        m.animFrom = [from[1] * sq, from[0] * sq]
        m.animTo = poster.translation
        poster.translation = m.animFrom
        m.animClock.Mark()
        m.animTimer.control = "start"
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
    t = 1 - (1 - t) * (1 - t)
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
