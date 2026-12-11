<img src="https://raw.githubusercontent.com/usrgames/usr.games/main/site/card.png" alt="The sign #!/usr/games in green cells on a dark screen, and under it: an arcade in your terminal. free play.">

We make games that run in your terminal: drawn in its cells, played with its keys. Every one is free to play. The launcher, the site and the engine are open source; the games' code is not.

**The doors are open at [usr.games](https://usr.games).** Play a game right in its page, or take the games home with one line:

```
curl -fsSL https://usr.games/install.sh | sh
```

Eight so far: [`barrage(6)`](https://usr.games/barrage), [`breakshot(6)`](https://usr.games/breakshot), [`ladder(6)`](https://usr.games/ladder), [`putt(6)`](https://usr.games/putt), [`ringroll(6)`](https://usr.games/ringroll), [`round(6)`](https://usr.games/round), [`rustwake(6)`](https://usr.games/rustwake) and [`typebar(6)`](https://usr.games/typebar).

Talk with us on [Discord](https://discord.gg/uPFDehrccQ).

| Repository | What it holds |
|---|---|
| [usr.games](https://github.com/usrgames/usr.games) | The site: the front page, the devlog, the notices. |
| [tty1](https://github.com/usrgames/tty1) | The launcher: one command that opens the arcade, installs the games, keeps them current, and starts them. |
| [rustwake.6](https://github.com/usrgames/rustwake.6) | rustwake's releases, signed, as tty1 installs them. |
| [breakshot.6](https://github.com/usrgames/breakshot.6) | breakshot's releases, signed, as tty1 installs them. |
| [merryround.6](https://github.com/usrgames/merryround.6) | merryround's releases, signed, as tty1 installs them. |
| [glonk](https://github.com/usrgames/glonk) | The engine the games are drawn with, open source, for anyone making terminal games. |

Built on [glonk](https://glonk.dev).
