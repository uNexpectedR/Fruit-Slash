# Fruit Slash

Slash fruit with a machete. Endless: miss a fruit and you lose a life. Three lives ends the run. Bombs cost a life too.

Two ways to play:

- **HTML** (`index.html`, `game.js`, `input.js`, `physics.js`) — browser, webcam whole-hand tracking (MediaPipe) or mouse. Local only.
- **Basecamp** — a [gamekit](https://github.com/vpavlin/gamekit) module: C++ core (`fruit_slash_core`) plus QML view (`fruit_slash`). The pointer is the machete (mouse or touch). If this Basecamp build exposes a camera, **C** / **Use my hand** tracks the whole hand as the blade; mouse drag still wins. Install both packages, then Play.

## Play locally (HTML)

Camera needs localhost (or HTTPS). Mouse works without a camera.

```
python3 -m http.server 8765 --bind 127.0.0.1
```

Open http://127.0.0.1:8765/

## Install in Basecamp (catalog)

Paste this URL in Basecamp **Settings → Package Repositories → Add a repository**:

https://raw.githubusercontent.com/uNexpectedR/Fruit-Slash/cursor/darwin-arm64-f425/logos-repo.json

After that branch is merged, use the same path on `main`:

https://raw.githubusercontent.com/uNexpectedR/Fruit-Slash/main/logos-repo.json

That file is the catalog identity card ([catalogue format spec](https://github.com/logos-co/logos-modules-release-tool/blob/main/docs/catalog-format.md)). It points at `catalog/index.json`, which lists the hosted `.lgx` packages. Then open **Package Manager**, install `fruit_slash_core`, then `fruit_slash`. Confirm **Install anyway** if the packages are unsigned. The core depends on `delivery_module` ≥ 0.4.0.

This catalog's `.lgx` files are portable builds with **linux-amd64** and **darwin-arm64** (Apple Silicon) variants in each package.

## Install in Basecamp (local `.lgx`)

Requires Nix with flakes, and Logos Basecamp 0.4.0 or later. Flakes are pinned to `logos-module-builder` **0.4.0**, the tag the [module build docs](https://docs.logos.co/core/build-modules/build-and-run-a-logos-core-module.md) use for Testnet v0.4.0. The core depends on `delivery_module` ≥ 0.4.0 (leaderboard and claims).

Nix only sees files Git tracks, so `git add` new files before building.

1. Build the core, then the view (install **core first**):

   ```
   nix build ./core#lgx-portable --out-link result-core
   nix build ./ui#lgx-portable --out-link result-ui
   ```

   From the repo root, `nix build '.#lgx-portable'` builds the view only. Development Basecamp needs `.#lgx` (`-dev` variants) instead of `.#lgx-portable`. Released Basecamp installs only portable variants. See the [LGX bundling reference](https://docs.logos.co/core/reference/lgx-package-format-and-bundling-reference.md).

2. In Basecamp, open **Package Manager** → **Install Local Package**.

3. Install the core `.lgx` first (`result-core/logos-fruit_slash_core-module-lib.lgx` on this builder), then the view (`result-ui/logos-fruit_slash-module.lgx`). Confirm **Install anyway** if the packages are unsigned.

4. Fruit Slash appears in the sidebar. Click it, then **Play**. Drag the machete through fruit, or **Use my hand** if the camera is available. **P** pauses, **Esc** ends an endless run (the score counts), **C** toggles the camera.

The portable `.lgx` matches the machine that built it (`linux-amd64`, `linux-arm64`, or `darwin-arm64`). Released Basecamp on another OS/arch needs a package built on that platform (or merged with `lgx merge`).

## Package layout

| Path | Role |
| --- | --- |
| `index.html`, `game.js`, `input.js`, `physics.js` | HTML game (browser / camera hand) |
| `core/` | `fruit_slash_core` — integer rules, record, check, claim, leaderboard |
| `ui/` | `fruit_slash` — QML view (machete, Play, optional camera hand) |
| `verifier/spec_entry.cpp` | WASM verifier entry (Arcade / gifter) |
| `logos-repo.json` | Basecamp catalog identity (`indexUrl` → `catalog/index.json`) |
| `catalog/` | `index.json` + hosted portable `.lgx` packages |
| `icon.png` | 256×256 app icon |

## Rules tests

```
chmod +x core/test/run.sh && core/test/run.sh
```
