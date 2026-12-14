# Changelog

## v1.0.0 — Initial Release (WoW: Forever — Interface 16001)
- **Auto-Detecting Synced & Host Dual Mode:** Pings opponents via `C_ChatInfo.SendAddonMessage` (`WHISPER`/`INSTANCE_CHAT`/`PARTY`/`RAID`/`GUILD`) and falls back seamlessly to Host Mode using Blizzard's native `/roll` system messages.
- **Dungeon & LFG Instance Support:** Automatically routes invites, rules, nudges, and `"1"` chat joining through `INSTANCE_CHAT` when inside dungeon/LFG groups.
- **1v1 Duels:** Auto-fills opponents from your target, shows inline **Head-to-Head Rivalry** stats, supports **Best of 3** series, and includes one-click **Double or Nothing (2×)**.
- **Group & Raid Tables (3 Modes):** Supports **Last One Standing**, **One Loser Pays All**, and **Elimination** with persistent active-mode highlighting, a **30-second lobby countdown**, automatic mode-specific chat rules, a one-click **Rules** button, `"1"` chat joining, **Nudge**, and **Kick AFK**.
- **Net Debt Tabs & Live Trade Verification:** Auto-nets multi-game tabs per player in **Net Debts** (with an unpaid count badge on the Ledger tab), verifies/auto-fills gold live in the Blizzard Trade window, and settles tabs automatically on trade completion.
- **Session Leaderboard & Chat Export:** Track **History**, **Net Debts**, and **Session** stats with one-click chat export.
- **WoW: Forever 1.60.1 Native Safety & Polish:** Multi-word `First Last` and cross-realm name resolution, `issecretvalue()`/`pcall()` guards, `HIGH` strata above action bars, opt-in **Auto-Hide in Combat**, 10-language localization, localized `Category-*` TOC headers, and a 128×128 6-sided die circular rim-hugging minimap button.
