' Configuração da grade ao vivo do lichess (canais da Lichess TV, /api/tv/<canal>)

function gridChannels() as object
    return [
        { key: "best", label: "Destaques" },
        { key: "bullet", label: "Bullet" },
        { key: "blitz", label: "Blitz" },
        { key: "rapid", label: "Rápidas" },
        { key: "classical", label: "Clássicas" },
        { key: "ultraBullet", label: "UltraBullet" },
        { key: "chess960", label: "Chess960" },
        { key: "bot", label: "Bots" },
        { key: "computer", label: "Computador" }
    ]
end function

function gridTaskType() as string
    return "LiGamesTask"
end function

function gridBoardType() as string
    return "ChessBoard"
end function

function gridBoardPosition(g as object) as object
    return { fen: g.fen, flipped: g.orientation = "black", lastMove: g.lastMove, id: g.id, animate: true, check: g.check }
end function
