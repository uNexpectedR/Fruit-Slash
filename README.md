# Peer Swarm

A Logos-themed auto-shooter for [Logos Basecamp](https://docs.logos.co), built on [gamekit](https://github.com/vpavlin/gamekit). You are a sunglass tactical on park grass. Cops chase in groups. You start with a pistol.

## Play

**WASD** or arrows move. **Mouse** aims shots. **Space** or **Shift** dashes (i-frames, then a cooldown). Black-and-blue police arrive in **groups** from the edges.

- You start with a **pistol** that fires at the nearest cop on its own.
- **Drops** on the map: shotgun, machine gun, dual guns, dual shotguns, laser, dual lasers. A **shield** drop heals and explodes around you.
- **Trace** — stand still and Trace builds; the swarm speeds up.
- **Packets** — XP. Level up pauses the run: pick **1 of 3** from Relay, Onion Routing, ZK Shield, Mesh Burst, Bandwidth Boost.
- Score grows when you **hit** someone and when you **kill** them. **R** or **Enter** restarts immediately.

## Install in Basecamp (catalog)

Paste this URL in Basecamp **Settings → Package Repositories → Add a repository**:

https://raw.githubusercontent.com/uNexpectedR/Peer-Swarm/cursor/peer-swarm-catalog-021-2d30/logos-repo.json

After that branch is merged, use the same path on `main`:

https://raw.githubusercontent.com/uNexpectedR/Peer-Swarm/main/logos-repo.json

That file is the catalog identity card ([catalogue format spec](https://github.com/logos-co/logos-modules-release-tool/blob/main/docs/catalog-format.md)). It points at `catalog/index.json`, which lists hosted **0.2.1** portable `.lgx` packages (linux-amd64 and darwin-arm64) with the Delivery room-code duo from PR 12. Then open **Package Manager**, install `peer_swarm_core`, then `peer_swarm`. Confirm **Install anyway** if the packages are unsigned.

## Install in Basecamp (local `.lgx`)

Requires Nix with flakes, and Logos Basecamp 0.4.0 or later. Flakes are pinned to `logos-module-builder` **0.4.0**, the tag the [module build docs](https://docs.logos.co/core/build-modules/build-and-run-a-logos-core-module.md) use for Testnet v0.4.0. The core depends on `delivery_module` ≥ 0.4.0 (leaderboard and claims).

Nix only sees files Git tracks, so `git add` new files before building.

1. Build the core, then the view (install **core first**):

   ```
   nix build ./core#lgx-portable --out-link result-core
   nix build ./ui#lgx-portable --out-link result-ui
   ```

   From the repo root, `nix build '.#lgx-portable'` builds the view only. Development Basecamp needs `.#lgx` (`-dev` variants) instead of `.#lgx-portable`. Released Basecamp installs only portable variants. See the [LGX bundling reference](https://docs.logos.co/core/reference/lgx-package-format-and-bundling-reference.md).

2. In Basecamp, open **Package Manager → Install Local Package**.

3. Install the core `.lgx` first (`result-core/logos-peer_swarm_core-module-lib.lgx` on this builder), then the view (`result-ui/logos-peer_swarm-module.lgx`). Confirm **Install anyway** if the packages are unsigned.

4. Peer Swarm appears in the sidebar. **Play** is endless (leaderboard). **Play for a membership** is the claim run (gather packets, prove the work).

## Layout

Follows gamekit's core + view contract ([Bubble](https://github.com/vpavlin/gamekit/tree/main/games/bubble) is the arena example this game was shaped against):

| Path | Role |
| --- | --- |
| `core/` | `peer_swarm_core` — integer rules (`src/sim.hpp`, `src/game.hpp`), record, check, claim, leaderboard |
| `ui/` | `peer_swarm` — QML view (`qml/Main.qml`) |
| `verifier/spec_entry.cpp` | WASM verifier entry (Arcade / gifter) |
| `core/gk/` | vendored gamekit SDK (`sdk/gk`) |
| `logos-repo.json`, `catalog/` | Basecamp package repository (identity card + hosted portable `.lgx`) |

## Licence

MIT (`LICENSE`). Arcade and Basecamp maintainers may rebuild and redistribute the portable `.lgx` packages. Vendored `core/gk/` is gamekit (Apache-2.0 OR MIT).

## Rules tests

```
chmod +x core/test/run.sh && core/test/run.sh
```

Arcade-oriented local gate (rules tests, WASM verifier, native vs wasm):

```
chmod +x scripts/check-game.sh verifier/build.sh && scripts/check-game.sh
```

Linux portable `.lgx` for the Arcade mirror is built in CI, not on this Mac.
