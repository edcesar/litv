# litv — Lidraughts & Lichess na TV

Apps para assistir e praticar damas ([lidraughts.org](https://lidraughts.org)) e xadrez ([lichess.org](https://lichess.org)) na TV, tudo pelo controle remoto: partidas ao vivo, problemas, streak, temas e estudos.

## Instalar no Android TV

No app **Downloader** (da AFTVnews, grátis na Play Store da TV), digite no campo de endereço:

```
is.gd/litvtv
```

1. Play Store da TV → instale o **Downloader**.
2. Abra o Downloader, digite **`is.gd/litvtv`** e aperte **Go**.
3. Na primeira vez, libere a permissão de instalar apps para o Downloader quando a TV pedir.
4. **Instalar** → **Abrir**. O app aparece como **Lidraughts & Lichess**.

O link sempre entrega a versão mais recente (o mesmo que [releases/latest/download/litv.apk](https://github.com/edcesar/litv/releases/latest/download/litv.apk)); para atualizar, é só repetir os passos. Se o Google Play Protect avisar que o app é desconhecido, escolha **Instalar mesmo assim** (ele não vem da loja). Precisa de Android TV 5.0 ou mais novo e de internet.

## O que tem no app

| | Lidraughts (damas) | Lichess (xadrez) |
|---|---|---|
| **Ao vivo** | Grade com 15 partidas por canal e partida em tela cheia, com histórico de lances | Igual, com os canais da Lichess TV |
| **Problemas** | Problemas do lidraughts com a mesma lógica do site | Problemas aleatórios, **Streak** e **Temas** (60 temas) |
| **Estudos** | Estudos populares com comentários e setas do autor | Estudos por autor (Lichess, Bosburp, NoseKnowsAll, Eric Rosen) |

No Android TV, a partida em foco recebe os lances em tempo real (mesma conexão ao vivo dos sites).

## Projetos

| Pasta | O que é |
|---|---|
| [`android-tabuleiros/`](android-tabuleiros) | App para Android TV: interface em HTML/JS num WebView e um app nativo mínimo em Java (rede e WebSocket). `./build.sh` gera `out/litv.apk`; `./install.sh [IP-da-TV]` instala por `adb`. |
| [`roku-lidraughts/`](roku-lidraughts) | A mesma ideia para Roku (BrightScript/SceneGraph), instalado no modo desenvolvedor: `ROKU_PASS=senha ./deploy.sh [ip]`. |
| [`roku-clima/`](roku-clima) | App de clima de São Paulo para Roku. |

Os apps usam só as rotas públicas dos sites, sem login: os problemas não contam para o rating de ninguém.
