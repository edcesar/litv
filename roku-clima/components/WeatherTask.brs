' Busca o clima de São Paulo na Open-Meteo (sem chave de API).

sub init()
    m.top.functionName = "fetch"
end sub

sub fetch()
    url = "https://api.open-meteo.com/v1/forecast?latitude=-23.5505&longitude=-46.6333"
    url = url + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day"
    url = url + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
    url = url + "&timezone=America%2FSao_Paulo&forecast_days=6"

    transfer = CreateObject("roUrlTransfer")
    transfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
    transfer.InitClientCertificates()
    transfer.SetUrl(url)

    raw = transfer.GetToString()
    if raw = "" then
        m.top.error = "Sem conexão com o serviço de clima"
        return
    end if

    data = ParseJson(raw)
    if data = invalid or data.current = invalid or data.daily = invalid then
        m.top.error = "Resposta inválida do serviço de clima"
        return
    end if

    m.top.result = data
end sub
