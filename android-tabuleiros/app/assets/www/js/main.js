// Monta as duas casas (lidraughts e lichess) e a tela de escolha.
'use strict';

(function start() {
  const stage = document.getElementById('stage');
  fitStage();

  const draughts = new Home({
    name: 'Lidraughts',
    tabsLeft: 380,
    sections: [
      { label: 'Ao vivo', view: new GridView({
        boardKind: 'draughts',
        channels: [['best', 'Destaques'], ['bullet', 'Bullet'], ['blitz', 'Blitz'], ['rapid', 'Rápidas'], ['classical', 'Clássicas'], ['frisian', 'Frísia'], ['antidraughts', 'Antidamas'], ['brazilian', 'Brasileira'], ['russian', 'Russa']].map(([key, label]) => ({ key, label })),
        watch: Lidraughts.watchGrid,
        boardPosition: (g) => ({ fen: g.fen, size: g.size, flipped: g.orientation === 'black', lastMove: g.lastMove, id: g.id, animate: true }),
      }) },
      { label: 'Problemas', view: new DraughtsPuzzleView() },
      { label: 'Estudos', view: new DraughtsStudyView() },
    ],
    game: new GameView({ name: 'Lidraughts', boardKind: 'draughts', watch: Lidraughts.watchGame, moveSound: 'move', captureSound: 'capture' }),
  });

  const chess = new Home({
    name: 'Lichess',
    tabsLeft: 300,
    sections: [
      { label: 'Ao vivo', view: new GridView({
        boardKind: 'chess',
        channels: [['best', 'Destaques'], ['bullet', 'Bullet'], ['blitz', 'Blitz'], ['rapid', 'Rápidas'], ['classical', 'Clássicas'], ['ultraBullet', 'UltraBullet'], ['chess960', 'Chess960'], ['bot', 'Bots'], ['computer', 'Computador']].map(([key, label]) => ({ key, label })),
        watch: Lichess.watchGrid,
        boardPosition: (g) => ({ fen: g.fen, flipped: g.orientation === 'black', lastMove: g.lastMove, id: g.id, animate: true }),
      }) },
      { label: 'Problemas', view: new ChessPuzzleView('training') },
      { label: 'Streak', view: new ChessPuzzleView('streak') },
      { label: 'Temas', view: new ChessThemesView() },
      { label: 'Estudos', view: new ChessStudyView() },
    ],
    game: new GameView({ name: 'Lichess', boardKind: 'chess', watch: Lichess.watchGame, moveSound: 'chess_move', captureSound: 'chess_capture' }),
  });

  const homes = [
    { key: 'draughts', name: 'Lidraughts', text: 'Damas', image: 'img/card_draughts.png', home: draughts },
    { key: 'chess', name: 'Lichess', text: 'Xadrez', image: 'img/card_chess.png', home: chess },
  ];
  let current = null;
  const chooser = new Chooser(homes, (i) => {
    chooser.root.classList.add('hidden');
    current = homes[i].home;
    Prefs.set('home', homes[i].key);
    current.activate();
  });
  stage.append(chooser.root, draughts.root, chess.root);

  Keys.handler = (key) => {
    if (current) {
      if (current.handleKey(key)) return true;
      // Voltar na barra de seções: volta para a escolha do site
      if (key === 'back') {
        current.deactivate();
        current = null;
        chooser.root.classList.remove('hidden');
        chooser.render();
        return true;
      }
      return false;
    }
    return chooser.handleKey(key);
  };

  // Testes no PC: index.html#keys=right,OK,down... aperta as teclas em sequência
  const m = location.hash.match(/keys=([^&]*)/);
  if (m) {
    const keys = m[1].split(',').filter(Boolean);
    (async () => { await sleep(800); for (const k of keys) { if (/^\d+$/.test(k)) await sleep(parseInt(k, 10)); else { Keys.dispatch(k); await sleep(350); } } })();
  }
})();
