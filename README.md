# Fruit Slash

Webcam fruit-slicing canvas game. Your whole hand is a machete, or drag the mouse.

Endless: miss a fruit and you lose a life. Three lives ends the run. Bombs cost a life too.

The game is still static HTML (`index.html`, `game.js`, `input.js`, `physics.js`). This repo also wraps that same page as a Logos Basecamp `ui_qml` module so you can install it from a portable `.lgx` package.

A full [Logos Arcade](https://arcade.vpavlin.xyz/) / [gamekit](https://github.com/vpavlin/gamekit) listing (replayable scores, WASM verifier, RLN claims) needs a later C++ core with integer-only deterministic rules. This package does **not** do that: it keeps the HTML game and installs in Basecamp as a UI app.

## Play locally

Camera needs localhost (or HTTPS). Mouse works without a camera.

```
python3 -m http.server 8765 --bind 127.0.0.1
```

Open http://127.0.0.1:8765/

## Install in Basecamp

Requires Nix with flakes, and Logos Basecamp 0.4.0 or later. The flake is pinned to `logos-module-builder` **0.4.0**, the tag the [module build docs](https://docs.logos.co/core/build-modules/build-and-run-a-logos-core-module.md) use for Testnet v0.4.0.

1. From this repository:

   ```
   git add -A
   nix build '.#lgx-portable' --out-link result-lgx-portable
   ls result-lgx-portable/
   ```

   Nix only sees files Git tracks, so `git add` new files before building. The file is `logos-fruit_slash-module.lgx`. The portable variant matches the machine that built it (`linux-amd64`, `linux-arm64`, or `darwin-arm64`). Released Basecamp on another OS/arch needs a package built on that platform (or merged with `lgx merge`).

   Development builds of Basecamp need `nix build '.#lgx'` instead (`-dev` variants). Released Basecamp installs only portable variants. See the [LGX bundling reference](https://docs.logos.co/core/reference/lgx-package-format-and-bundling-reference.md).

2. In Basecamp, open **Package Manager** → **Install Local Package**.

3. Choose the `.lgx` file, then confirm **Install anyway** (the package is unsigned until you sign it).

4. Fruit Slash appears in the sidebar and in **Settings → Apps Inspector**. Click its icon to open it.

Mouse-drag play works in the wrapped WebView. Webcam / MediaPipe hands still need a camera and a network fetch of the hands model; Basecamp's QML sandbox may block that, in which case use the local HTML server above.

## Package layout

| Path | Role |
| --- | --- |
| `index.html`, `game.js`, `input.js`, `physics.js` | The HTML game (edit these) |
| `qml/Main.qml` | Basecamp view: Qt WebView over the HTML page |
| `qml/web/` | Copy of the HTML game, bundled with the view. After editing the root files, run `scripts/sync-qml-web.sh` |
| `metadata.json` | Module identity (`fruit_slash`, `type: ui_qml`) |
| `flake.nix` | `mkLogosQmlModule`, pinned to `logos-module-builder/0.4.0` |
| `icon.png` | 256×256 app icon (required for `ui_qml`) |
