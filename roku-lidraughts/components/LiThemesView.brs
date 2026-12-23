' Temas dos problemas do lichess (nomes da tradução pt-BR do site).
' Escolher um tema abre os problemas dele; Voltar retorna à lista.

sub init()
    m.themes = [
        { group: "Recomendados", key: "mix", name: "Mistura saudável" },
        { group: "Recomendados", key: "opening", name: "Abertura" },
        { group: "Recomendados", key: "middlegame", name: "Meio-jogo" },
        { group: "Recomendados", key: "endgame", name: "Finais" },
        { group: "Mates", key: "mate", name: "Xeque-mate" },
        { group: "Mates", key: "mateIn1", name: "Mate em 1" },
        { group: "Mates", key: "mateIn2", name: "Mate em 2" },
        { group: "Mates", key: "mateIn3", name: "Mate em 3" },
        { group: "Mates", key: "mateIn4", name: "Mate em 4" },
        { group: "Mates", key: "mateIn5", name: "Mate em 5 ou mais" },
        { group: "Mates", key: "backRankMate", name: "Mate do corredor" },
        { group: "Mates", key: "smotheredMate", name: "Mate de Philidor (mate sufocado)" },
        { group: "Mates", key: "anastasiaMate", name: "Mate Anastasia" },
        { group: "Mates", key: "arabianMate", name: "Mate árabe" },
        { group: "Mates", key: "hookMate", name: "Mate gancho" },
        { group: "Mates", key: "bodenMate", name: "Mate de Boden" },
        { group: "Mates", key: "doubleBishopMate", name: "Mate de dois bispos" },
        { group: "Mates", key: "dovetailMate", name: "Mate de Cozio" },
        { group: "Motivos", key: "fork", name: "Garfo (ou duplo)" },
        { group: "Motivos", key: "pin", name: "Cravada" },
        { group: "Motivos", key: "skewer", name: "Raio X" },
        { group: "Motivos", key: "discoveredAttack", name: "Ataque descoberto" },
        { group: "Motivos", key: "doubleCheck", name: "Xeque duplo" },
        { group: "Motivos", key: "sacrifice", name: "Sacrifício" },
        { group: "Motivos", key: "hangingPiece", name: "Peça pendurada" },
        { group: "Motivos", key: "trappedPiece", name: "Peça presa" },
        { group: "Motivos", key: "exposedKing", name: "Rei exposto" },
        { group: "Motivos", key: "kingsideAttack", name: "Ataque na ala do Rei" },
        { group: "Motivos", key: "queensideAttack", name: "Ataque na ala da dama" },
        { group: "Motivos", key: "advancedPawn", name: "Peão avançado" },
        { group: "Motivos", key: "promotion", name: "Promoção" },
        { group: "Motivos", key: "attackingF2F7", name: "Atacando f2 ou f7" },
        { group: "Avançados", key: "deflection", name: "Desvio" },
        { group: "Avançados", key: "attraction", name: "Atração" },
        { group: "Avançados", key: "clearance", name: "Lance útil" },
        { group: "Avançados", key: "interference", name: "Interferência" },
        { group: "Avançados", key: "intermezzo", name: "Lance intermediário" },
        { group: "Avançados", key: "quietMove", name: "Lance de preparação" },
        { group: "Avançados", key: "xRayAttack", name: "Ataque em raio X" },
        { group: "Avançados", key: "zugzwang", name: "Zugzwang" },
        { group: "Avançados", key: "defensiveMove", name: "Movimento defensivo" },
        { group: "Avançados", key: "capturingDefender", name: "Capture o defensor" },
        { group: "Avançados", key: "underPromotion", name: "Subpromoção" },
        { group: "Avançados", key: "enPassant", name: "En passant" },
        { group: "Avançados", key: "castling", name: "Roque" },
        { group: "Finais", key: "rookEndgame", name: "Finais de torres" },
        { group: "Finais", key: "pawnEndgame", name: "Finais de peões" },
        { group: "Finais", key: "bishopEndgame", name: "Finais de bispo" },
        { group: "Finais", key: "knightEndgame", name: "Finais de cavalo" },
        { group: "Finais", key: "queenEndgame", name: "Finais de dama" },
        { group: "Finais", key: "queenRookEndgame", name: "Finais de dama e torre" },
        { group: "Duração", key: "oneMove", name: "Problema de um lance" },
        { group: "Duração", key: "short", name: "Problema curto" },
        { group: "Duração", key: "long", name: "Problema longo" },
        { group: "Duração", key: "veryLong", name: "Problema muito longo" },
        { group: "Objetivo", key: "crushing", name: "Punindo" },
        { group: "Objetivo", key: "advantage", name: "Vantagem" },
        { group: "Objetivo", key: "equality", name: "Igualdade" },
        { group: "Origem", key: "master", name: "Partidas de mestres" },
        { group: "Origem", key: "masterVsMaster", name: "Partidas de mestre vs mestre" },
        { group: "Origem", key: "superGM", name: "Super partidas de GMs" }
    ]
    m.columns = 4
    m.visibleRows = 8
    m.focusIndex = 0
    m.firstRow = 0
    m.puzzle = m.top.findNode("puzzle")
    m.list = m.top.findNode("list")
    m.open = false
    buildTiles()
    render()
end sub

sub buildTiles()
    container = m.top.findNode("tiles")
    m.tiles = []
    for i = 0 to m.columns * m.visibleRows - 1
        group = container.createChild("Group")
        group.translation = [(i mod m.columns) * 446, (i \ m.columns) * 108]
        bg = group.createChild("Rectangle")
        bg.width = 430
        bg.height = 96
        name = group.createChild("Label")
        name.translation = [20, 10]
        name.width = 400
        name.color = "0xFFFFFFFF"
        name.font = makeFont("font:BoldSystemFontFile", 30)
        kind = group.createChild("Label")
        kind.translation = [20, 54]
        kind.width = 400
        kind.color = "0x9A958CFF"
        kind.font = makeFont("font:SystemFontFile", 24)
        m.tiles.Push({ group: group, bg: bg, name: name, kind: kind })
    end for
end sub

sub render()
    for i = 0 to m.tiles.Count() - 1
        t = m.tiles[i]
        index = m.firstRow * m.columns + i
        if index < m.themes.Count() then
            t.group.visible = true
            t.name.text = m.themes[index].name
            t.kind.text = m.themes[index].group
        else
            t.group.visible = false
        end if
    end for
    updateFocus()
end sub

sub updateFocus()
    focused = m.top.focused = true
    for i = 0 to m.tiles.Count() - 1
        if focused and m.firstRow * m.columns + i = m.focusIndex then
            m.tiles[i].bg.color = "0x4A463FFF"
        else
            m.tiles[i].bg.color = "0x302E2AFF"
        end if
    end for
    if focused then
        m.top.findNode("listHint").text = "OK: resolver problemas do tema  ·  Cima (na primeira linha): seções"
    else
        m.top.findNode("listHint").text = ""
    end if
    m.puzzle.focused = focused
end sub

sub onActive()
    m.puzzle.active = m.top.active and m.open
end sub

sub openTheme(index as integer)
    t = m.themes[index]
    m.open = true
    m.list.visible = false
    m.puzzle.visible = true
    m.puzzle.angle = t.key
    m.puzzle.angleName = t.name
    m.puzzle.focused = m.top.focused
    m.puzzle.active = true
    m.puzzle.callFunc("restart")
end sub

sub closeTheme()
    m.open = false
    m.puzzle.active = false
    m.puzzle.visible = false
    m.list.visible = true
    updateFocus()
end sub

function handleKey(key as dynamic) as dynamic
    if m.open then
        if m.puzzle.callFunc("handleKey", key) then return true
        if key = "back" then
            closeTheme()
            return true
        end if
        return false
    end if

    count = m.themes.Count()
    col = m.focusIndex mod m.columns
    if key = "up" then
        if m.focusIndex < m.columns then return false
        m.focusIndex = m.focusIndex - m.columns
    else if key = "down" then
        if m.focusIndex + m.columns < count then
            m.focusIndex = m.focusIndex + m.columns
        else if (m.focusIndex \ m.columns) < (count - 1) \ m.columns then
            m.focusIndex = count - 1
        end if
    else if key = "left" then
        if col > 0 then m.focusIndex = m.focusIndex - 1
    else if key = "right" then
        if col < m.columns - 1 and m.focusIndex + 1 < count then m.focusIndex = m.focusIndex + 1
    else if key = "OK" then
        openTheme(m.focusIndex)
        return true
    else
        return false
    end if

    row = m.focusIndex \ m.columns
    if row < m.firstRow then m.firstRow = row
    if row >= m.firstRow + m.visibleRows then m.firstRow = row - m.visibleRows + 1
    render()
    return true
end function
