' Tela de escolha entre as casas (lidraughts e lichess) e o som dos lances.

sub init()
    m.settings = CreateObject("roRegistrySection", "config")
    m.toast = m.top.findNode("toast")
    m.toastTimer = CreateObject("roSGNode", "Timer")
    m.toastTimer.duration = 2
    m.toastTimer.observeField("fire", "hideToast")
    m.top.appendChild(m.toastTimer)

    m.chooser = m.top.findNode("chooser")
    m.homes = [
        { key: "draughts", name: "Lidraughts", text: "Damas", image: "pkg:/images/card_draughts.png", node: m.top.findNode("draughts") },
        { key: "chess", name: "Lichess", text: "Xadrez", image: "pkg:/images/card_chess.png", node: m.top.findNode("chess") }
    ]
    buildCards()

    ' Abre na escolha, já apontando para o último site usado
    m.choice = 0
    if m.settings.Read("home") = "chess" then m.choice = 1
    m.current = invalid
    showChooser()
    m.top.setFocus(true)
end sub

sub buildCards()
    container = m.top.findNode("cards")
    m.cards = []
    for i = 0 to m.homes.Count() - 1
        h = m.homes[i]
        group = container.createChild("Group")
        group.translation = [i * 680, 0]
        ring = group.createChild("Rectangle")
        ring.translation = [-8, -8]
        ring.width = 616
        ring.height = 536
        ring.color = "0xF0C674FF"
        bg = group.createChild("Rectangle")
        bg.width = 600
        bg.height = 520
        bg.color = "0x302E2AFF"
        image = group.createChild("Poster")
        image.uri = h.image
        image.width = 360
        image.height = 360
        image.translation = [120, 30]
        name = group.createChild("Label")
        name.translation = [0, 400]
        name.width = 600
        name.horizAlign = "center"
        name.text = h.name
        name.color = "0xFFFFFFFF"
        name.font = makeFont("font:BoldSystemFontFile", 48)
        text = group.createChild("Label")
        text.translation = [0, 462]
        text.width = 600
        text.horizAlign = "center"
        text.text = h.text
        text.color = "0x9A958CFF"
        text.font = makeFont("font:SystemFontFile", 30)
        m.cards.Push(ring)
    end for
    updateCards()
end sub

sub updateCards()
    for i = 0 to m.cards.Count() - 1
        m.cards[i].visible = i = m.choice
    end for
end sub

sub openHome(index as integer)
    m.chooser.visible = false
    h = m.homes[index]
    h.node.visible = true
    h.node.active = true
    m.current = h.node
    m.settings.Write("home", h.key)
    m.settings.Flush()
end sub

sub showChooser()
    if m.current <> invalid then
        m.current.active = false
        m.current.visible = false
    end if
    m.current = invalid
    m.chooser.visible = true
    updateCards()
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

function makeFont(uri as string, size as integer) as object
    font = CreateObject("roSGNode", "Font")
    font.uri = uri
    font.size = size
    return font
end function

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "options" then
        toggleSound()
        return true
    end if

    if m.current <> invalid then
        if m.current.callFunc("handleKey", key) then return true
        ' Voltar na barra de seções: volta para a escolha do site
        if key = "back" then
            showChooser()
            return true
        end if
        return false
    end if

    if key = "left" and m.choice > 0 then
        m.choice = m.choice - 1
    else if key = "right" and m.choice < m.homes.Count() - 1 then
        m.choice = m.choice + 1
    else if key = "OK" then
        openHome(m.choice)
    else
        return key <> "back"
    end if
    updateCards()
    return true
end function
