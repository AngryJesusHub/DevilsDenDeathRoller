# Devils Den Death Roller by Angry Jesus

A modern dark-glass **1–1000 Death Roll** gambling addon built natively for **World of Warcraft: Forever (`Interface: 16001`)** under **Angry Jesus Addons**.

Designed to work seamlessly whether **both players** or **only the host** has the addon installed—in the open world, raids, guilds, and LFG dungeons (`INSTANCE_CHAT`).

## Features
- **Auto-Detecting Synced & Host Dual Mode:** Pings opponents via `C_ChatInfo.SendAddonMessage` and falls back to Host Mode using Blizzard's native `/roll` (`CHAT_MSG_SYSTEM`) as the single source of truth.
- **Full WoW: Forever `First Last` & Dungeon Support:** Resolves multi-word and cross-realm names automatically and routes dungeon/LFG group invites, rules, nudges, and `"1"` joins through `INSTANCE_CHAT`.
- **1v1 Duels:** Auto-target fill, Drop-In listening mode, inline **Head-to-Head Rivalries**, **Best of 3** series toggle, and one-click **Double or Nothing (2×)**.
- **Group & Raid Tables:** **Last One Standing**, **One Loser Pays All**, and **Elimination** (lowest roll eliminated each round until the Final 2 Death Roll) with a **30-second lobby countdown**, automatic chat rules, **Nudge**, and **Kick AFK**.
- **Net Debt Tabs & Live Trade Verification:** Automatically nets multi-game tabs per player, auto-fills or verifies gold live in the Blizzard Trade window, and marks tabs **Paid** automatically when the trade completes.
- **Zero-Bloat Opt-In Design:** Optional chat announcements, sound effects, turn timer, and **Auto-Hide in Combat** all start OFF by default. Includes 10-language localization and a circular rim-hugging 6-sided die minimap icon.

## Slash Commands
- `/dr`, `/deathroll`, or `/dddr` — Toggle the Devils Den Death Roller window
- `/dr reset` — Reset window position to screen center

## Automated CurseForge Releases (Optional)
This repository includes `.pkgmeta` and `.github/workflows/release.yml` powered by `BigWigsMods/packager`:
1. Add `## X-Curse-Project-ID: <your_project_id>` to `DevilsDenDeathRoller.toc`.
2. Add your CurseForge API token as `CF_API_KEY` in **Settings -> Secrets and variables -> Actions**.
3. Push a tag (e.g. `git tag v1.0.0 && git push origin v1.0.0`) to automatically build and publish to GitHub Releases and CurseForge.

## License
MIT License — Copyright (c) 2026 Angry Jesus.
