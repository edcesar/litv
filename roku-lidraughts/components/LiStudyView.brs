' Estudos do lichess por autor. A leitura é igual à dos estudos de damas:
' esquerda/direita andam na linha principal, cima/baixo trocam de capítulo,
' com os comentários e as setas/círculos do autor.

sub init()
    m.authors = [
        { user: "lichess", label: "Lichess" },
        { user: "Bosburp", label: "Bosburp" },
        { user: "NoseKnowsAll", label: "NoseKnowsAll" },
        { user: "EricRosen", label: "Eric Rosen" }
    ]
    m.list = m.top.findNode("list")
    m.viewer = m.top.findNode("viewer")
    m.listMessage = m.top.findNode("listMessage")
    m.board = m.top.findNode("board")
    m.shapes = m.top.findNode("shapes")
    m.comment = m.top.findNode("comment")
    m.moveInfo = m.top.findNode("moveInfo")

    m.authorIndex = 0
    m.studies = []
    m.focusArea = "list"
    m.focusIndex = 0
    m.firstRow = 0
    m.visibleRows = 8
    m.mode = "list"
    m.loaded = false
    m.study = invalid
    m.nodes = []
    m.nodeIndex = 0
    m.flipped = false
    m.requestTag = 0

    ' Lista embutida no app (tools/gerar_estudos.py); a atualizada chega depois
    m.snapshot = ParseJson(ReadAsciiFile("pkg:/data/studies.json"))
    if m.snapshot = invalid then m.snapshot = {}

    ' Uma task para as listas (lentas) e outra para abrir estudos, sem fila entre elas
    m.task = CreateObject("roSGNode", "LiStudyTask")
    m.task.observeField("response", "onResponse")
    m.task.control = "run"
    m.listTask = CreateObject("roSGNode", "LiStudyTask")
    m.listTask.observeField("response", "onListResponse")
    m.listTask.control = "run"
    m.refreshed = {}

    buildTabs()
    buildRows()
    m.top.findNode("viewerHint").text = "Esquerda / direita: lances  ·  Cima / baixo: capítulos  ·  Voltar: lista"
    updateFocus()
end sub

sub onActive()
    if m.top.active and not m.loaded then loadAuthor()
end sub

sub request(req as object)
    m.requestTag = m.requestTag + 1
    req.tag = m.requestTag
    m.task.request = req
end sub

sub onResponse()
    r = m.task.response
    if r.tag <> m.requestTag then return
    if r.kind = "study" then
        onStudy(r)
    else
        onChapter(r)
    end if
end sub

' ---------- Lista ----------

sub buildTabs()
    container = m.top.findNode("tabs")
    m.tabs = []
    for i = 0 to m.authors.Count() - 1
        group = container.createChild("Group")
        group.translation = [i * 236, 0]
        bg = group.createChild("Rectangle")
        bg.width = 226
        bg.height = 56
        label = group.createChild("Label")
        label.width = 226
        label.height = 52
        label.horizAlign = "center"
        label.vertAlign = "center"
        label.text = m.authors[i].label
        label.font = makeFont("font:BoldSystemFontFile", 30)
        line = group.createChild("Rectangle")
        line.width = 226
        line.height = 4
        line.translation = [0, 52]
        line.color = "0xF0C674FF"
        m.tabs.Push({ bg: bg, label: label, line: line })
    end for
end sub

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

sub loadAuthor()
    m.loaded = true
    m.studies = []
    user = m.authors[m.authorIndex].user
    if m.snapshot[user] <> invalid then m.studies = m.snapshot[user]
    m.focusIndex = 0
    m.firstRow = 0
    m.listMessage.text = ""
    if m.studies.Count() = 0 then m.listMessage.text = "Carregando os estudos…"
    renderRows()
    if not m.refreshed.DoesExist(user) then m.listTask.request = { kind: "list", user: user }
end sub

sub onListResponse()
    r = m.listTask.response
    if r.ok <> true then
        if m.studies.Count() = 0 then m.listMessage.text = "Não consegui carregar os estudos. OK: tentar de novo"
        return
    end if
    user = r.data.user
    m.refreshed[user] = true
    m.snapshot[user] = r.data.list
    if user = m.authors[m.authorIndex].user then onList(r)
end sub

sub onList(r as object)
    if r.ok <> true then
        if m.studies.Count() = 0 then m.listMessage.text = "Não consegui carregar os estudos. OK: tentar de novo"
        return
    end if
    ' Lista atualizada: mantém o estudo em foco, se ele continuar na lista
    focusedId = ""
    if m.focusIndex < m.studies.Count() then focusedId = m.studies[m.focusIndex].id
    m.studies = r.data.list
    m.focusIndex = 0
    for i = 0 to m.studies.Count() - 1
        if m.studies[i].id = focusedId then m.focusIndex = i
    end for
    if m.focusIndex < m.firstRow or m.focusIndex >= m.firstRow + m.visibleRows then m.firstRow = m.focusIndex
    m.listMessage.text = ""
    if m.studies.Count() = 0 then m.listMessage.text = "Nenhum estudo público desse autor"
    renderRows()
end sub

sub renderRows()
    for i = 0 to m.visibleRows - 1
        row = m.rows[i]
        index = m.firstRow + i
        if index < m.studies.Count() then
            s = m.studies[index]
            row.group.visible = true
            row.name.text = stripSymbols(s.name)
            row.info.text = m.authors[m.authorIndex].label + "  ·  atualizado em " + formatDate(s.updatedAt)
        else
            row.group.visible = false
        end if
    end for
    updateFocus()
end sub

function formatDate(ms as dynamic) as string
    if ms = invalid then return "?"
    dt = CreateObject("roDateTime")
    dt.FromSeconds(Int(ms / 1000))
    day = dt.GetDayOfMonth().ToStr()
    month = dt.GetMonth().ToStr()
    if Len(day) < 2 then day = "0" + day
    if Len(month) < 2 then month = "0" + month
    return day + "/" + month + "/" + dt.GetYear().ToStr()
end function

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
    m.board.position = { fen: "8/8/8/8/8/8/8/8 w - - 0 1" }
    clearShapes()
    request({ kind: "study", id: s.id })
end sub

sub closeStudy()
    m.mode = "list"
    m.viewer.visible = false
    m.list.visible = true
    m.study = invalid
    updateFocus()
end sub

sub onStudy(r as object)
    if m.study = invalid then return
    if r.ok <> true or r.data.chapters.Count() = 0 then
        m.comment.text = "Não consegui carregar o estudo. Voltar: lista"
        return
    end if
    m.study.chapters = r.data.chapters
    loadChapter(0)
end sub

sub loadChapter(index as integer)
    m.chapterIndex = index
    m.nodes = []
    m.moveInfo.text = ""
    m.comment.text = "Carregando o capítulo…"
    clearShapes()
    showChapterTitle()
    request({ kind: "chapter", id: m.study.id, index: index })
end sub

sub showChapterTitle()
    total = m.study.chapters.Count()
    title = "Capítulo " + (m.chapterIndex + 1).ToStr() + " de " + total.ToStr()
    name = m.study.chapters[m.chapterIndex]
    if name <> "" then title = title + "  ·  " + name
    m.top.findNode("chapter").text = title
end sub

sub onChapter(r as object)
    if m.study = invalid then return
    if r.ok <> true then
        m.comment.text = "Não consegui ler esse capítulo. Cima / baixo: outros capítulos"
        return
    end if
    m.nodes = r.data.nodes
    m.flipped = r.data.orientation = "black"
    m.nodeIndex = 0
    showNode(false)
end sub

sub showNode(animate as boolean)
    if m.nodes.Count() = 0 then return
    node = m.nodes[m.nodeIndex]
    m.board.position = { fen: node.fen, flipped: m.flipped, lastMove: node.uci, id: "study" + m.study.id + m.chapterIndex.ToStr(), animate: animate }

    total = m.nodes.Count() - 1
    if m.nodeIndex = 0 then
        text = "Posição inicial"
        if total > 0 then text = text + "  ·  " + total.ToStr() + " lances"
        m.moveInfo.text = text
    else
        ' número do lance pela FEN (o capítulo pode começar no meio da partida)
        parts = node.fen.Split(" ")
        number = Int(Val(parts[5]))
        dots = "... "
        if parts[1] = "b" then
            dots = ". "
        else
            number = number - 1
        end if
        m.moveInfo.text = number.ToStr() + dots + node.san + "  ·  lance " + m.nodeIndex.ToStr() + " de " + total.ToStr()
    end if
    m.comment.text = node.comment

    clearShapes()
    for each sh in node.shapes
        drawShape(sh)
    end for
end sub

' ---------- Setas e círculos ----------

sub clearShapes()
    m.shapes.removeChildrenIndex(m.shapes.getChildCount(), 0)
end sub

function squareCenter(name as string) as dynamic
    cell = 110
    if Len(name) < 2 then return invalid
    col = Asc(LCase(Left(name, 1))) - Asc("a")
    row = 8 - Int(Val(Mid(name, 2, 1)))
    if col < 0 or col > 7 or row < 0 or row > 7 then return invalid
    if m.flipped then
        row = 7 - row
        col = 7 - col
    end if
    return [(col + 0.5) * cell, (row + 0.5) * cell]
end function

sub drawShape(sh as object)
    colors = { G: "0x15781BFF", R: "0x882020FF", B: "0x003088FF", Y: "0xE68F00FF" }
    color = colors.G
    if colors.DoesExist(sh.brush) then color = colors[sh.brush]
    cell = 110
    a = squareCenter(sh.orig)
    if a = invalid then return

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

    b = squareCenter(sh.dest)
    if b = invalid then return
    dx = b[0] - a[0]
    dy = b[1] - a[1]
    length = Sqr(dx * dx + dy * dy)
    if length = 0 then return
    angle = angleOf(dy, dx)
    head = cell * 0.5
    thick = cell * 0.17

    line = group.createChild("Rectangle")
    line.color = color
    line.width = length - head * 0.9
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
    for i = 0 to m.tabs.Count() - 1
        t = m.tabs[i]
        selected = i = m.authorIndex
        t.line.visible = selected
        if selected and focused and m.focusArea = "tabs" then
            t.bg.color = "0x4A463FFF"
        else
            t.bg.color = "0x00000000"
        end if
        if selected then t.label.color = "0xFFFFFFFF" else t.label.color = "0x8A857CFF"
    end for
    for i = 0 to m.visibleRows - 1
        if focused and m.focusArea = "list" and m.firstRow + i = m.focusIndex then
            m.rows[i].bg.color = "0x4A463FFF"
        else
            m.rows[i].bg.color = "0x302E2AFF"
        end if
    end for
end sub

function handleKey(key as dynamic) as dynamic
    if m.mode = "viewer" then return viewerKey(key)

    count = m.studies.Count()
    if m.focusArea = "tabs" then
        if key = "left" and m.authorIndex > 0 then
            m.authorIndex = m.authorIndex - 1
            loadAuthor()
        else if key = "right" and m.authorIndex < m.authors.Count() - 1 then
            m.authorIndex = m.authorIndex + 1
            loadAuthor()
        else if (key = "down" or key = "OK") and count > 0 then
            m.focusArea = "list"
        else if key = "OK" then
            loadAuthor()
        else
            return key <> "back" and key <> "up"
        end if
        updateFocus()
        return true
    end if

    if key = "up" then
        if m.focusIndex = 0 then
            m.focusArea = "tabs"
            updateFocus()
            return true
        end if
        m.focusIndex = m.focusIndex - 1
    else if key = "down" then
        if m.focusIndex < count - 1 then m.focusIndex = m.focusIndex + 1
    else if key = "OK" then
        if count = 0 then
            loadAuthor()
        else
            openStudy(m.studies[m.focusIndex])
        end if
        return true
    else if key = "back" then
        return false
    else
        return key = "left" or key = "right"
    end if
    if m.focusIndex < m.firstRow then m.firstRow = m.focusIndex
    if m.focusIndex >= m.firstRow + m.visibleRows then m.firstRow = m.focusIndex - m.visibleRows + 1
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
            playSound(m.nodes[m.nodeIndex].capture = true)
        end if
    else if key = "left" then
        if m.nodeIndex > 0 then
            m.nodeIndex = m.nodeIndex - 1
            showNode(false)
            if m.nodeIndex > 0 then playSound(m.nodes[m.nodeIndex].capture = true)
        end if
    else if key = "up" then
        if m.study <> invalid and m.chapterIndex > 0 then loadChapter(m.chapterIndex - 1)
    else if key = "down" then
        if m.study <> invalid and m.chapterIndex < m.study.chapters.Count() - 1 then loadChapter(m.chapterIndex + 1)
    else
        return false
    end if
    return true
end function
