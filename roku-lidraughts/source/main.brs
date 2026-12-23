sub Main()
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.SetMessagePort(port)
    ' Som dos lances: preferência guardada na TV, ligado por padrão.
    ' Criado antes da cena para as telas já encontrarem o campo no init.
    settings = CreateObject("roRegistrySection", "config")
    screen.getGlobalNode().addFields({ sound: settings.Read("sound") <> "0" })
    screen.CreateScene("MainScene")
    screen.Show()

    while true
        msg = wait(0, port)
        if type(msg) = "roSGScreenEvent" and msg.IsScreenClosed() then return
    end while
end sub
