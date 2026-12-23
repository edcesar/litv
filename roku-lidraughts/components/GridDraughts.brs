' Configuração da grade ao vivo do lidraughts (canais de /games/<canal>)

function gridChannels() as object
    return [
        { key: "best", label: "Destaques" },
        { key: "bullet", label: "Bullet" },
        { key: "blitz", label: "Blitz" },
        { key: "rapid", label: "Rápidas" },
        { key: "classical", label: "Clássicas" },
        { key: "frisian", label: "Frísia" },
        { key: "antidraughts", label: "Antidamas" },
        { key: "brazilian", label: "Brasileira" },
        { key: "russian", label: "Russa" }
    ]
end function

function gridTaskType() as string
    return "GamesTask"
end function

function gridBoardType() as string
    return "MiniBoard"
end function

function gridBoardPosition(g as object) as object
    return { fen: g.fen, size: g.size, flipped: g.orientation = "black", lastMove: g.lastMove, id: g.id, animate: true }
end function
