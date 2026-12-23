' Estudos do lidraughts. /study/all/popular traz a lista (JSON, 14 por página);
' /study/<id>/<capítulo> traz os capítulos e a linha principal do capítulo
' (treeParts), com a FEN de cada lance, os comentários e as setas do autor.

sub init()
    m.list = m.top.findNode("list")
    m.viewer = m.top.findNode("viewer")
    m.listMessage = m.top.findNode("listMessage")
    m.listHint = m.top.findNode("listHint")
    m.board = m.top.findNode("board")
    m.shapes = m.top.findNode("shapes")
    m.comment = m.top.findNode("comment")
    m.moveInfo = m.top.findNode("moveInfo")

    m.studies = []
    m.page = 0
    m.hasMore = true
    m.loadingList = false
    m.focusIndex = 0
    m.firstRow = 0
    m.visibleRows = 8
    m.mode = "list"

    m.study = invalid
    m.firstLoad = ""
    m.nodes = []
    m.nodeIndex = 0
    m.n = 10
    m.flipped = false

    buildRows()
    m.top.findNode("viewerHint").text = "Esquerda / direita: lances  ·  Cima / baixo: capítulos  ·  Voltar: lista"
    updateFocus()
end sub

sub onActive()
    if m.top.active and m.page = 0 and not m.loadingList then loadPage()
end sub

' ---------- Lista ----------

sub buildRows()
    container = m.top.findNode("rows")
    m.rows = []
    for i = 0 to m.visibleRows - 1
        group = container.createChild("Group")
        group.translation = [0, i * 108]
        group.visible = false
        bg = group.createChild("Rectangle")
        bg.width = 1770
        bg.height = 100
        name = group.createChild("Label")
        name.translation = [24, 8]
        name.width = 1720
        name.color = "0xFFFFFFFF"
        name.font = makeFont("font:BoldSystemFontFile", 34)
        info = group.createChild("Label")
        info.translation = [24, 56]
        info.width = 1720
        info.color = "0x9A958CFF"
        info.font = makeFont("font:SystemFontFile", 26)
        m.rows.Push({ group: group, bg: bg, name: name, info: info })
    end for
end sub

sub loadPage()
    m.loadingList = true
    if m.studies.Count() = 0 then m.listMessage.text = "Carregando os estudos…"
    m.listHttp = CreateObject("roSGNode", "HttpTask")
    m.listHttp.observeField("response", "onPage")
    m.listHttp.request = { url: "https://lidraughts.org/study/all/popular?page=" + (m.page + 1).ToStr(), json: true }
    m.listHttp.control = "run"
end sub

sub onPage()
    m.loadingList = false
    r = m.listHttp.response
    if r.ok <> true or r.data.paginator = invalid then
        if m.studies.Count() = 0 then m.listMessage.text = "Não consegui carregar os estudos. OK: tentar de novo"
        return
    end if
    pag = r.data.paginator
    m.page = m.page + 1
    for each s in pag.currentPageResults
        chapters = []
        if s.chapters <> invalid then chapters = s.chapters
        owner = ""
        if s.owner <> invalid then owner = s.owner.name
        m.studies.Push({ id: s.id, name: stripSymbols(s.name), owner: owner, likes: s.likes, chapters: chapters })
    end for
    m.hasMore = pag.nextPage <> invalid and pag.currentPageResults.Count() > 0
    m.listMessage.text = ""
    renderRows()
end sub

sub renderRows()
    for i = 0 to m.visibleRows - 1
        row = m.rows[i]
        index = m.firstRow + i
        if index < m.studies.Count() then
            s = m.studies[index]
            row.group.visible = true
            row.name.text = s.name
            preview = []
            for each c in s.chapters
                preview.Push(stripSymbols(c))
            end for
            info = s.owner + "  ·  " + s.likes.ToStr() + " curtidas"
            if preview.Count() > 0 then info = info + "  ·  " + preview.Join(", ")
            row.info.text = info
        else
            row.group.visible = false
        end if
    end for
    updateFocus()
end sub

' ---------- Leitura ----------

sub openStudy(s as object)
    m.mode = "viewer"
    m.study = { id: s.id, name: s.name, chapters: [] }
    m.chapterIndex = 0
    m.nodes = []
    m.list.visible = false
    m.viewer.visible = true
    m.top.findNode("studyName").text = s.name
    m.top.findNode("chapter").text = ""
    m.moveInfo.text = ""
    m.comment.text = "Carregando o estudo…"
    clearShapes()
    loadChapter("")
end sub

sub closeStudy()
    m.mode = "list"
    m.viewer.visible = false
    m.list.visible = true
    m.study = invalid
    updateFocus()
end sub

' chapterId vazio = capítulo em que o estudo está aberto no site
sub loadChapter(chapterId as string)
    url = "https://lidraughts.org/study/" + m.study.id
    if chapterId <> "" then url = url + "/" + chapterId
    m.chapterHttp = CreateObject("roSGNode", "HttpTask")
    m.chapterHttp.observeField("response", "onChapter")
    m.chapterHttp.request = { url: url, json: true, tag: m.study.id }
    m.chapterHttp.control = "run"
end sub

sub onChapter()
    r = m.chapterHttp.response
    if m.study = invalid or r.tag <> m.study.id then return
    if r.ok <> true or r.data.study = invalid or r.data.analysis = invalid then
        m.comment.text = "Não consegui carregar o capítulo. Voltar: lista"
        return
    end if
    st = r.data.study
    a = r.data.analysis
    if st.chapters <> invalid then m.study.chapters = st.chapters

    ' Começa sempre pelo primeiro capítulo
    chapterId = ""
    if st.chapter <> invalid then chapterId = st.chapter.id
    if m.nodes.Count() = 0 and m.chapterIndex = 0 and m.study.chapters.Count() > 0 and chapterId <> m.study.chapters[0].id and m.firstLoad <> m.study.id then
        m.firstLoad = m.study.id
        loadChapter(m.study.chapters[0].id)
        return
    end if
    m.firstLoad = m.study.id
    for i = 0 to m.study.chapters.Count() - 1
        if m.study.chapters[i].id = chapterId then m.chapterIndex = i
    end for

    m.chapterId = chapterId
    m.n = 10
    if a.game <> invalid and a.game.variant <> invalid and a.game.variant.board <> invalid then m.n = a.game.variant.board.size[0]
    m.flipped = a.orientation = "black"
    m.nodes = []
    if a.treeParts <> invalid then m.nodes = a.treeParts
    m.nodeIndex = 0

    title = "Capítulo " + (m.chapterIndex + 1).ToStr() + " de " + m.study.chapters.Count().ToStr()
    if m.study.chapters.Count() > 0 then title = title + "  ·  " + stripSymbols(m.study.chapters[m.chapterIndex].name)
    m.top.findNode("chapter").text = title
    showNode(false)
end sub

sub showNode(animate as boolean)
    if m.nodes.Count() = 0 then return
    node = m.nodes[m.nodeIndex]
    lastMove = ""
    if node.uci <> invalid then lastMove = node.uci
    m.board.position = { fen: node.fen, size: m.n, flipped: m.flipped, lastMove: lastMove, id: "study" + m.chapterId, animate: animate }

    total = m.nodes.Count() - 1
    if m.nodeIndex = 0 then
        text = "Posição inicial"
        if total > 0 then text = text + "  ·  " + total.ToStr() + " lances"
        m.moveInfo.text = text
    else
        number = ((node.ply + 1) \ 2).ToStr()
        dots = ". "
        if turnFromFen(node.fen) = "white" then dots = "... "
        m.moveInfo.text = number + dots + node.san + "  ·  lance " + m.nodeIndex.ToStr() + " de " + total.ToStr()
    end if

    texts = []
    if node.comments <> invalid then
        for each c in node.comments
            if c.text <> invalid then texts.Push(stripSymbols(c.text))
        end for
    end if
    m.comment.text = texts.Join(Chr(10) + Chr(10))

    clearShapes()
    if node.shapes <> invalid then
        for each sh in node.shapes
            drawShape(sh)
        end for
    end if
end sub

' ---------- Setas e círculos do autor ----------

sub clearShapes()
    m.shapes.removeChildrenIndex(m.shapes.getChildCount(), 0)
end sub

function squareCenter(sq as integer) as object
    cell = 880 / m.n
    rc = squareRowCol(sq, m.n, m.flipped)
    return [(rc[1] + 0.5) * cell, (rc[0] + 0.5) * cell]
end function

sub drawShape(sh as object)
    colors = { green: "0x15781BFF", red: "0x882020FF", blue: "0x003088FF", yellow: "0xE68F00FF" }
    color = colors.green
    if sh.brush <> invalid and colors.DoesExist(sh.brush) then color = colors[sh.brush]
    if sh.orig = invalid then return
    orig = Int(Val(sh.orig))
    cell = 880 / m.n
    a = squareCenter(orig)

    group = m.shapes.createChild("Group")
    group.opacity = 0.75
    if sh.dest = invalid or sh.dest = sh.orig then
        ring = group.createChild("Poster")
        ring.uri = "pkg:/images/ring.png"
        ring.blendColor = color
        ring.width = cell * 0.96
        ring.height = cell * 0.96
        ring.translation = [a[0] - cell * 0.48, a[1] - cell * 0.48]
        return
    end if

    b = squareCenter(Int(Val(sh.dest)))
    dx = b[0] - a[0]
    dy = b[1] - a[1]
    length = Sqr(dx * dx + dy * dy)
    if length = 0 then return
    angle = angleOf(dy, dx)
    head = cell * 0.5
    thick = cell * 0.17
    shaft = length - head * 0.9

    line = group.createChild("Rectangle")
    line.color = color
    line.width = shaft
    line.height = thick
    line.scaleRotateCenter = [0, thick / 2]
    line.translation = [a[0], a[1] - thick / 2]
    line.rotation = -angle

    tip = group.createChild("Poster")
    tip.uri = "pkg:/images/arrow_head.png"
    tip.blendColor = color
    tip.width = head
    tip.height = head
    tip.scaleRotateCenter = [0, head / 2]
    tip.translation = [b[0] - dx / length * head, b[1] - dy / length * head - head / 2]
    tip.rotation = -angle
end sub

' ---------- Foco e controle remoto ----------

sub updateFocus()
    focused = m.top.focused = true
    for i = 0 to m.visibleRows - 1
        row = m.rows[i]
        if focused and m.firstRow + i = m.focusIndex then
            row.bg.color = "0x4A463FFF"
        else
            row.bg.color = "0x302E2AFF"
        end if
    end for
    if focused then
        m.listHint.text = "OK: abrir  ·  Cima: seções"
    else
        m.listHint.text = ""
    end if
end sub

function handleKey(key as dynamic) as dynamic
    if m.mode = "viewer" then return viewerKey(key)

    count = m.studies.Count()
    if key = "OK" and count = 0 then
        if not m.loadingList then loadPage()
        return true
    end if
    if key = "up" then
        if m.focusIndex = 0 then return false
        m.focusIndex = m.focusIndex - 1
    else if key = "down" then
        if m.focusIndex < count - 1 then m.focusIndex = m.focusIndex + 1
    else if key = "OK" then
        openStudy(m.studies[m.focusIndex])
        return true
    else if key = "back" then
        return false
    else
        return key = "left" or key = "right"
    end if

    ' Rolagem e próxima página perto do fim
    if m.focusIndex < m.firstRow then m.firstRow = m.focusIndex
    if m.focusIndex >= m.firstRow + m.visibleRows then m.firstRow = m.focusIndex - m.visibleRows + 1
    if m.hasMore and not m.loadingList and m.focusIndex >= count - 3 then loadPage()
    renderRows()
    return true
end function

function viewerKey(key as dynamic) as dynamic
    if key = "back" then
        closeStudy()
        return true
    end if
    last = m.nodes.Count() - 1
    if key = "right" or key = "OK" then
        if m.nodeIndex < last then
            m.nodeIndex = m.nodeIndex + 1
            showNode(true)
            playSound(m.nodes[m.nodeIndex].san.Instr("x") >= 0)
        end if
    else if key = "left" then
        if m.nodeIndex > 0 then
            m.nodeIndex = m.nodeIndex - 1
            showNode(false)
            if m.nodeIndex > 0 then playSound(m.nodes[m.nodeIndex].san.Instr("x") >= 0)
        end if
    else if key = "up" then
        if m.chapterIndex > 0 then changeChapter(m.chapterIndex - 1)
    else if key = "down" then
        if m.chapterIndex < m.study.chapters.Count() - 1 then changeChapter(m.chapterIndex + 1)
    else
        return false
    end if
    return true
end function

sub changeChapter(index as integer)
    m.chapterIndex = index
    m.nodes = []
    m.moveInfo.text = ""
    m.comment.text = "Carregando o capítulo…"
    m.top.findNode("chapter").text = "Capítulo " + (index + 1).ToStr() + " de " + m.study.chapters.Count().ToStr() + "  ·  " + stripSymbols(m.study.chapters[index].name)
    clearShapes()
    loadChapter(m.study.chapters[index].id)
end sub
