sub init()
    m.clock = m.top.findNode("clock")
    m.date = m.top.findNode("date")
    m.temp = m.top.findNode("temp")
    m.condition = m.top.findNode("condition")
    m.details = m.top.findNode("details")
    m.status = m.top.findNode("status")

    buildForecastCards()

    ' Relógio atualizado a cada segundo
    m.clockTimer = CreateObject("roSGNode", "Timer")
    m.clockTimer.duration = 1
    m.clockTimer.repeat = true
    m.clockTimer.observeField("fire", "updateClock")
    m.clockTimer.control = "start"
    updateClock()

    ' Clima atualizado a cada 15 minutos
    m.weatherTimer = CreateObject("roSGNode", "Timer")
    m.weatherTimer.duration = 900
    m.weatherTimer.repeat = true
    m.weatherTimer.observeField("fire", "loadWeather")
    m.weatherTimer.control = "start"
    loadWeather()

    m.top.setFocus(true)
end sub

' ---------- Relógio ----------

sub updateClock()
    now = saoPauloNow()
    m.clock.text = pad2(now.GetHours()) + ":" + pad2(now.GetMinutes())
    m.date.text = weekdayName(now.GetDayOfWeek()) + ", " + now.GetDayOfMonth().ToStr() + " de " + monthName(now.GetMonth())
end sub

' Horário de Brasília fixo (UTC-3, sem horário de verão desde 2019),
' independente do fuso configurado na TV
function saoPauloNow() as object
    now = CreateObject("roDateTime")
    now.FromSeconds(now.AsSeconds() - 3 * 3600)
    return now
end function

' ---------- Clima ----------

sub loadWeather()
    m.status.text = "Atualizando…"
    m.task = CreateObject("roSGNode", "WeatherTask")
    m.task.observeField("result", "onWeather")
    m.task.observeField("error", "onWeatherError")
    m.task.control = "run"
end sub

sub onWeatherError()
    m.status.text = m.task.error + " — tentando de novo em 15 min"
end sub

sub onWeather()
    data = m.task.result
    current = data.current
    daily = data.daily

    m.temp.text = round(current.temperature_2m) + "°"
    m.condition.text = weatherText(current.weather_code, current.is_day = 1)
    m.details.text = "Sensação " + round(current.apparent_temperature) + "°   ·   Umidade " + round(current.relative_humidity_2m) + "%   ·   Vento " + round(current.wind_speed_10m) + " km/h"
    if daily.temperature_2m_max.Count() > 0 then
        m.details.text = m.details.text + chr(10) + "Hoje: máx " + round(daily.temperature_2m_max[0]) + "°  mín " + round(daily.temperature_2m_min[0]) + "°   ·   Chuva " + round(daily.precipitation_probability_max[0]) + "%"
    end if

    ' Dias 1..5 (o índice 0 é hoje)
    for i = 0 to m.cards.Count() - 1
        d = i + 1
        card = m.cards[i]
        if d < daily.time.Count() then
            card.day.text = dayLabel(daily.time[d], d)
            card.cond.text = weatherText(daily.weather_code[d], true)
            card.range.text = round(daily.temperature_2m_max[d]) + "° / " + round(daily.temperature_2m_min[d]) + "°"
            card.rain.text = "Chuva " + round(daily.precipitation_probability_max[d]) + "%"
        end if
    end for

    now = saoPauloNow()
    m.status.text = "Atualizado às " + pad2(now.GetHours()) + ":" + pad2(now.GetMinutes()) + "  ·  Dados: Open-Meteo"
end sub

sub buildForecastCards()
    container = m.top.findNode("forecast")
    m.cards = []
    cardWidth = 336
    for i = 0 to 4
        group = container.createChild("Group")
        group.translation = [i * cardWidth, 0]
        card = {
            day: makeLabel(group, 0, "font:BoldSystemFontFile", 40, "0xFFFFFFFF"),
            cond: makeLabel(group, 70, "font:SystemFontFile", 30, "0xFFD479FF"),
            range: makeLabel(group, 140, "font:BoldSystemFontFile", 48, "0xFFFFFFFF"),
            rain: makeLabel(group, 220, "font:SystemFontFile", 28, "0x7FB8F0FF")
        }
        m.cards.Push(card)
    end for
end sub

function makeLabel(parent as object, y as integer, fontUri as string, size as integer, color as string) as object
    label = parent.createChild("Label")
    label.translation = [0, y]
    label.width = 316
    label.wrap = true
    label.color = color
    font = CreateObject("roSGNode", "Font")
    font.uri = fontUri
    font.size = size
    label.font = font
    return label
end function

' ---------- Textos ----------

' Códigos WMO usados pela Open-Meteo
function weatherText(code as integer, isDay as boolean) as string
    if code = 0 then
        if isDay then return "Céu limpo"
        return "Noite limpa"
    end if
    if code = 1 then return "Poucas nuvens"
    if code = 2 then return "Parcialmente nublado"
    if code = 3 then return "Nublado"
    if code = 45 or code = 48 then return "Neblina"
    if code >= 51 and code <= 57 then return "Garoa"
    if code >= 61 and code <= 67 then return "Chuva"
    if code >= 71 and code <= 77 then return "Neve"
    if code >= 80 and code <= 82 then return "Pancadas de chuva"
    if code >= 85 and code <= 86 then return "Neve"
    if code >= 95 then return "Tempestade"
    return "—"
end function

function dayLabel(isoDate as string, offset as integer) as string
    if offset = 1 then return "Amanhã"
    dt = CreateObject("roDateTime")
    dt.FromISO8601String(isoDate + "T12:00:00")
    return weekdayName(dt.GetDayOfWeek())
end function

function weekdayName(index as integer) as string
    names = ["Domingo", "Segunda", "Terça", "Quarta", "Quinta", "Sexta", "Sábado"]
    return names[index]
end function

function monthName(month as integer) as string
    names = ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"]
    return names[month - 1]
end function

function round(value as dynamic) as string
    if value = invalid then return "--"
    return CInt(value).ToStr()
end function

function pad2(n as integer) as string
    if n < 10 then return "0" + n.ToStr()
    return n.ToStr()
end function
