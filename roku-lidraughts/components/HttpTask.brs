sub init()
    m.top.functionName = "fetchUrl"
end sub

sub fetchUrl()
    req = m.top.request
    result = { ok: false, data: invalid, tag: req.tag }

    port = CreateObject("roMessagePort")
    transfer = CreateObject("roUrlTransfer")
    transfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
    transfer.InitClientCertificates()
    transfer.EnableEncodings(true)
    if req.json = true then transfer.AddHeader("Accept", "application/vnd.lidraughts.v1+json")
    transfer.SetMessagePort(port)
    transfer.SetUrl(req.url)

    if transfer.AsyncGetToString() then
        msg = wait(15000, port)
        if type(msg) <> "roUrlEvent" then
            transfer.AsyncCancel()
        else if msg.GetResponseCode() = 200 then
            body = msg.GetString()
            ' Página HTML com "lidraughts.puzzle = {...}</script>"
            if req.marker <> invalid then
                i = body.Instr(req.marker)
                if i >= 0 then
                    body = body.Mid(i + Len(req.marker))
                    j = body.Instr("</script>")
                    if j >= 0 then body = body.Left(j)
                    body = body.Trim()
                    if Right(body, 1) = ";" then body = Left(body, Len(body) - 1)
                else
                    body = ""
                end if
            end if
            data = ParseJson(body)
            if data <> invalid then
                result.ok = true
                result.data = data
            end if
        end if
    end if
    m.top.response = result
end sub
