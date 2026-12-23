' Seções (ao vivo, problemas, estudos) e a partida em foco por cima da grade.

sub init()
    m.settings = CreateObject("roRegistrySection", "config")
    m.toast = m.top.findNode("toast")
    m.toastTimer = CreateObject("roSGNode", "Timer")
    m.toastTimer.duration = 2
    m.toastTimer.observeField("fire", "hideToast")
    m.top.appendChild(m.toastTimer)

    m.grid = m.top.findNode("grid")
    m.game = m.top.findNode("game")
    m.grid.observeField("selected", "onSelected")
    m.grid.channel = "best"
    m.header = m.top.findNode("header")

    m.sectionList = [
        { label: "Ao vivo", view: m.grid },
        { label: "Problemas", view: m.top.findNode("puzzle") },
        { label: "Estudos", view: m.top.findNode("study") }
    ]
    m.section = 0
    m.onSections = false
    buildSections()
    showSection()
    m.global.observeField("sound", "updateSoundInfo")
    updateSoundInfo()
    m.top.setFocus(true)
end sub

sub buildSections()
    container = m.top.findNode("sections")
    m.sectionNodes = []
    for i = 0 to m.sectionList.Count() - 1
        group = container.createChild("Group")
        group.translation = [i * 210, 0]
        bg = group.createChild("Rectangle")
        bg.width = 200
        bg.height = 64
        label = group.createChild("Label")
        label.width = 200
        label.height = 60
        label.horizAlign = "center"
        label.vertAlign = "center"
        label.text = m.sectionList[i].label
        label.font = makeFont("font:BoldSystemFontFile", 32)
        line = group.createChild("Rectangle")
        line.width = 200
        line.height = 4
        line.translation = [0, 60]
        line.color = "0xF0C674FF"
        m.sectionNodes.Push({ bg: bg, label: label, line: line })
    end for
end sub

' Mostra só a seção escolhida (as outras param de atualizar)
sub showSection()
    for i = 0 to m.sectionList.Count() - 1
        view = m.sectionList[i].view
        current = i = m.section
        view.visible = current
        view.active = current
    end for
    updateSections()
end sub

sub updateSections()
    for i = 0 to m.sectionNodes.Count() - 1
        node = m.sectionNodes[i]
        selected = i = m.section
        node.line.visible = selected
        if selected and m.onSections then
            node.bg.color = "0x4A463FFF"
        else
            node.bg.color = "0x00000000"
        end if
        if selected then
            node.label.color = "0xFFFFFFFF"
        else
            node.label.color = "0x8A857CFF"
        end if
    end for
    for each item in m.sectionList
        item.view.focused = not m.onSections
    end for
end sub

sub updateSoundInfo()
    m.top.findNode("soundInfo").text = "*: " + soundState()
end sub

sub onSelected()
    m.grid.active = false
    m.grid.visible = false
    m.header.visible = false
    m.game.visible = true
    m.game.gameRef = m.grid.selected
end sub

sub closeGame()
    m.game.gameRef = { id: "" }
    m.game.visible = false
    m.header.visible = true
    m.grid.visible = true
    m.grid.active = true
end sub

' Botão ✱ do controle: liga ou desliga o som dos lances
sub toggleSound()
    m.global.sound = not m.global.sound
    value = "0"
    if m.global.sound then value = "1"
    m.settings.Write("sound", value)
    m.settings.Flush()
    text = "Som dos lances: desligado"
    if m.global.sound then text = "Som dos lances: ligado"
    m.top.findNode("toastText").text = text
    m.toast.visible = true
    m.toastTimer.control = "stop"
    m.toastTimer.control = "start"
end sub

sub hideToast()
    m.toast.visible = false
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "options" then
        toggleSound()
        return true
    end if
    if m.game.visible then
        if key = "back" then
            closeGame()
            return true
        end if
        return m.game.callFunc("handleKey", key)
    end if

    if m.onSections then
        if key = "left" and m.section > 0 then
            m.section = m.section - 1
            showSection()
        else if key = "right" and m.section < m.sectionList.Count() - 1 then
            m.section = m.section + 1
            showSection()
        else if key = "down" or key = "OK" then
            m.onSections = false
            updateSections()
        else if key = "back" then
            return false
        end if
        return true
    end if

    if m.sectionList[m.section].view.callFunc("handleKey", key) then return true
    if key = "up" then
        m.onSections = true
        updateSections()
        return true
    end if
    return false
end function
