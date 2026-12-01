# GearScore2 — Project Notes

**Author:** Sorcher @ Icecrown  
**Client:** WoW 3.3.5a build 12340 (Interface 30300)  
**Inspiration:** `readonly\GearScoreLite` (read-only)  
**Addon:** `GearScore2\` v0.1.0

---

## Local-only policy & deploy

- **Local-only development:** work only on this PC. Do **not** create git commits, branches, remotes, PRs, or GitHub changes unless Morten explicitly asks.
- **Deploy script:** `C:\Users\mlolw\Coding\Projects\Addons\GS 2.0\tools\00_update_addon_dest_folder.ps1`
- **Destination:** `C:\MLO\Software\World of Warcraft 3.3.5a\Interface\AddOns\GearScore2\`
- **Agents must run the deploy script after every `GearScore2` change** (robocopy `/MIR` clean sync).

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "C:\Users\mlolw\Coding\Projects\Addons\GS 2.0\tools\00_update_addon_dest_folder.ps1"
```

### 2026-12-01 — Deploy script added

- Created `tools\00_update_addon_dest_folder.ps1`; ran once — dest synced (6 files).

### 2026-12-01 — Loading `...` + mouseover preempt

- Loading UI is plain `GearScore: ...` (no hourglass / `...loading`).
- Inspect queue: still **one** outstanding `NotifyInspect`; priority FIFO for warm-up.
- **Preempt:** mouseover of a *different* GUID abandons in-flight (epoch bump → ignore late READY), requeues abandoned at lower priority, puts mouseover at front and starts ASAP. Same GUID in-flight → keep waiting, show `...`. Mouseover always beats nearby/party.

### 2026-12-01 — Inspect overlay position + no slot icon GS

- Inspect `GS:` / `ILevel:` anchored lower on `InspectModelFrame` bottom (Character paperdoll anchors unchanged).
- Removed per-slot GearScore numbers on Character/Inspect gear icons; item tooltip GS kept.

### 2026-12-01 — Tooltip height spam fix

- Root cause: loading cache notifies called `GameTooltip:SetUnit`, re-entering `OnTooltipSetUnit` and stacking `AddDoubleLine` (tooltip grew full-height).
- Fix: at most one `GearScore:` line (in-place update / clear extras); refresh only on ready/failed (not loading); no `SetUnit` refresh; re-entrancy guard; dropped `Show()` from unit hook.

### 2026-12-01 — Inspect overlay stale on unit swap

- Cause: InspectFrame stays shown when clicking another player, so OnShow never re-ran; overlay kept previous GS. Opportunistic GetScore could also read the previous inspect buffer.
- Fix: hook `NotifyInspect`/`InspectUnit`, GUID watch while open, `INSPECT_READY`/inventory refresh; show `...` on GUID change; inspect priority preempts; no stale non-player immediate GetScore.

### 2026-12-01 — Inspect slot tooltip empty (Shoulders-only)

- Cause: Overlay refresh / slot hover / warm-up called `NotifyInspect` again while Inspect UI was open, racing Blizzard’s single inspect buffer so slot tips lost item links.
- Fix: while Inspect is open — observe only (`RefreshFromInspectUI` / `OnBlizzardNotifyInspect`), pause queue+warm-up `NotifyInspect`, no SetInventoryItem inspect spam; still refresh overlay on unit GUID change via observe + READY.

### 2026-12-01 — Load banner

- On `PLAYER_LOGIN`, once: `|cff66ccffGearScore 2.0|r|cffffffff loaded.|r` then `|cff888888- by Sorcher@Icecrown|r` (SBChatfilter-style).

### 2026-12-01 — Transmog real-item scoring + mouseover loading stuck

- On `INSPECT_READY` / inspect gear ready: `CaptureSlotTipLinks` once via SetInventoryItem→GetItem (same as slot hover), cache per GUID/slot; aggregates (`GetSlotScoreLink`) prefer that cache. Not every score tick. No NotifyInspect while Inspect open. Hover also `RememberSlotTipLink` via GameTooltip hook. `SCORING_REVISION = 8`. Dump manual/off.
- Mouseover while Inspect open: mouseover-priority may `NotifyInspect` (preempt); tip shows `...` then real GS without click/close. After score, restore `InspectFrame.unit` via `NotifyInspect` so Inspect gear returns. Warm-up still paused. Own notifies suppressed in Inspect UI hook.

### 2026-12-01 — Performance pass (behavior-preserving)

Notable wins:
- Aggregate `GetScore` skips per-item color `GetQuality`; cheaper enchant parse; reuse MH/OH links; upvalue hot APIs.
- OnUpdate: skip `ProcessQueue` when idle; fold Inspect GUID watch into cache tick (one entrypoint).
- Warm-up: no duplicate raid scan in nearby; skip nameplates if `nameplate1` missing; skip nearby when queue full+busy; hoisted consider closure.
- Cache entry reuse; static resolve-token list; tooltip line scan reuses extras buffer / no `string.format` key.

---

## Progress

### 2026-12-01 — Implementation started (v0.1.0)

- Created `GearScore2\` with TOC Title `GearScore 2.0`, Author `Sorcher @ Icecrown`, Notes `Improved & optimized version of GearScoreLite.`, Interface `30300`.
- **Score.lua** — exact Lite formula/tables (`ItemTypes`, `Formula`, `Quality`), enchant penalty, Hunter MH/OH/ranged multipliers, Titan Grip 0.5, score-gradient `GetQuality` / `GetQualityRGB`.
- **InspectCache.lua** — GUID cache TTL **5 min**; priority FIFO queue (cap **~10**), mouseover preempt; one outstanding `NotifyInspect`; `INSPECT_READY` + timed poll fallback; OOR/fail backoff **5–10 s**; nearby warm-up max **5** friendlies, rescan **2 s**; party/raid auto-queue always on.
- **Tooltips.lua** — unit `AddDoubleLine` `GearScore: N` / `(iLevel: M)`; loading `...`; refresh on cache update; item tips on GameTooltip / ItemRef / ShoppingTooltip1–2; no HunterScore / Compare / Special.
- **CharacterUI.lua** — paperdoll `GS:` / `ILevel:` overlay (Lite yellow-rect anchors); Inspect overlay lower on model pane; no per-slot icon overlays (tooltip GS only).
- **GearScore2.lua** — events, OnUpdate queue/warm-up, `/gs2 cache`.
- Unique `GearScore2` / `GearScore2*` globals — disable GearScoreLite to avoid double lines.
- `readonly\GearScoreLite` untouched.

### 2026-12-01 — Research + decisions locked (plan phase)

- Researched GearScoreLite; plan D1–D10 locked. Naming / scope / drop list as above.
- Plan path (Context): `docs/gearscore-2-development-plan.md` in the Project store.

### Scoring constants (ported)

- Scale `1.8618`; rarity remaps (0/1→2 @0.005, 5→4 @1.3, 7→3 @ilvl 187.05); shirt slot 4 skipped; avg iLevel `floor(sum/count)`.

### Loading display

- Plain `...` (e.g. `GearScore: ...`).

---

## Install / test

1. Run `tools\00_update_addon_dest_folder.ps1` (syncs into the 3.3.5a `Interface\AddOns\GearScore2` folder).
2. **Disable GearScoreLite** (and any other GearScore) to avoid duplicate tooltip lines.
3. Restart client or `/reload`.
4. Smoke matrix:
   - Self paperdoll: `GS:` / `ILevel:` update on equip change (no numbers on slot icons).
   - Item tooltip on bag/equipped piece shows `GearScore` + iLevel.
   - Friendly mouseover: `...` → numbers after inspect; re-hover within 5 min = instant cache; mouseover preempts warm-up inspect.
   - Party/raid: background warm-up fills cache without mouseover.
   - OOR / hostile: `N/A` (not hidden).
   - Inspect frame: same overlay + slot GS when Blizzard_InspectUI loads.
   - Hunter / Titan Grip sanity vs Lite on same gear.
   - `/gs2 cache` prints your score.

### 2026-12-01 — GEA-4 ExtraFuncs duel popup (implemented)

- `ExtraFuncs.lua` lives **inside** `GearScore2\` and is loaded from `GearScore2.toc` (not a separate addon).
- GearScore2: `GetScore` sums resilience in the same slot pass; cache stores `entry.resilience`; `SCORING_REVISION = 16`.
- Duel `DUEL_REQUESTED` popup: GS (cache/`...` + gradient), Resilience, icons 13/14/16 (blank if empty; hover tip via hyperlink when Inspect open), labels under Accept/Decline, auto-grow/restore height.
- Deploy script syncs **GearScore2 only** (and removes any leftover `AddOns\ExtraFuncs`).
- Plan: Project store `docs/extrafuncs-duel-popup-plan.md`.

### 2026-12-01 — Duel popup chrome not showing (fix)

- Cause: panel was anchored below Accept/Decline while buttons sit on the popup bottom edge → content clipped off-frame; event-only attach could race `StaticPopup_Show`.
- Fix: grow popup, lift buttons, place panel in bottom space; hook `StaticPopup_Show` + wrap `StaticPopupDialogs["DUEL_REQUESTED"].OnShow` (no HookScript OnShow — errors if missing in 3.3.5); paint `...` immediately; temp `GS2.EF_DEBUG` chat prints on load/attach.
- TOC: `ExtraFuncs.lua` last after core.
- FrameXML.log: `Error loading ExtraFuncs.lua` — this client rejects **any new TOC .lua file** (even a 2-line stub; same for `DuelPopup.lua`). `loadfile` is also nil in the sandbox (caused the in-game error at GearScore2.lua:113).
- Fix: keep editable `ExtraFuncs.lua` on disk; deploy script embeds it into `GearScore2.lua` between `GS2_EXTRAFUNCS_BEGIN/END`; TOC lists only the original 5 lua files. No FrameXML GearScore2 error after reload.
- Polish: icons 26px (−20%), ±5px icon-row margins, higher bottom pad so icons sit inside border; removed EF debug chat / redundant re-attach noise.
- Ship 1.0.0: stripped dump/debug slash paths; ExtraFuncs embedded-only in install; README.txt; release zip via deploy (`dist\GearScore2-1.0.0.zip`).

### Next

- GEA-2: in-game manual test matrix; tune nearby load if cities stutter.
- GEA-4: in-game duel smoke (cold/warm cache, empty trinket, Inspect open, Accept/Decline cleanup).
