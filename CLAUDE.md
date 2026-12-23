# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

GlassMiniMapBar is a **minimap button collector for World of Warcraft: Forever 1.60.1** (Interface
`16001`), written in **Lua 5.1**. It's a single-owner project (Spotnick), on the same stack and
conventions as the sibling Forever addons `..\GlassUnitFrames`, `..\GlassXp` (GlassPanel),
`..\AltStable` and `..\Priestly`. When this file doesn't cover something, check how those handle
it before you invent a new idiom.

**Goal:** a streamlined, liquid-glass replacement for the owner's **HidingBar** setup
(by sfmict, **GPLv3**, so this addon is GPLv3 too and may adapt its code; reference copy at
`C:\Projects\WoW\References\Addons\MapMinimap\HidingBar`). The owner used one HidingBar
feature: one bar that pops out from its own minimap button on hover, holding every addon's
minimap button. So we keep only that:
- a **launcher**: our own LibDBIcon button on the minimap ring, wearing the glass orb;
- a **glass bar** (the shared LibGlass-1.0 material) beside it, holding the collected buttons;
- **Options > AddOns** panel: a dual list box (Hidden | Shown in bar, arrows, Up/Down for
  the order), hover or click, layout, skin;
- optional **last used**: the launcher wears the last button clicked, and right-click repeats it;
- **Blizzard's AddOns compartment in the bar** (v1.1.0, option on by default): its entries become
  bar buttons and the AddOns button is hidden (`Compartment.lua`);
- a **public API** (v1.1.0, `PublicAPI.lua`, contract in `docs/PUBLIC-API.md`): another addon's
  button as the launcher, and the glass tint. Glass MiniMap (`..\GlassMiniMap`) uses it; GlassMaps
  will. Bump `PUBLIC_API_VERSION` on any incompatible change.
- **Glass UI's suite** (#37, `Suite.lua`): Glass UI (`..\GlassUI`, optional) can tell us to
  wear its Pearl material and its live tint. Its contract is GlassUI's `docs/SUITE.md` and
  `docs/SUITE-LOOK.md` (`GlassUI.Suite`, API 1); `Suite.lua` mirrors Glass MiniMap's (its
  `docs/PLAN-suite.md`). Our own material (`material`: Pearl by default, Clean, Classic) is
  suspended but kept while following.

Not ported, on purpose: multiple bars, profiles, free-floating bars, Masque, LibDataBroker
launchers as bar buttons, grabbing Blizzard's default minimap buttons (the AddOns compartment's
*entries* are the one exception, as our own buttons), manual grab lists, the
drag-to-reorder UI, locales. Order is the user's (Up/Down in the options), then alphabetical.

**Status: first version, running in game** (collection, skin and layout confirmed on 70009).
The rest of the in-game checklist under "Unmeasured" is still open.

## Layout

TOC load order: `Libs\LibGlass-1.0\LibGlass-1.0.xml` → the vendored `Libs\*` → `Compat.lua` → `Glass.lua` → `Suite.lua` → `Orb.lua` →
`Collector.lua` → `Compartment.lua` → `Bar.lua` → `PublicAPI.lua` → `Options.lua` → `GlassMiniMapBar.lua`.
The TOC has `## OptionalDeps: GlassUI`, so Glass UI loads first when it's enabled.

- **`Libs\`**: LibStub, CallbackHandler-1.0, LibDataBroker-1.1, LibDBIcon-1.0 (MINOR 56), copied
  from HidingBar, committed, and listed file by file in the TOC (no XML), so deploy copies them
  straight from the TOC. The TOC's one XML line is `Libs\LibGlass-1.0` (gitignored), which
  deploy skips and leaves to LibGlass's own deploy (see **The glass material**).
  Other addons embed their own copies; LibStub keeps the newest. The libs are embedded because
  LibDBIcon is both how the launcher lives on the ring and how we hear about new buttons.
- **`Compat.lua`**: `GlassMiniMapBar.API`: `Print`, `IsSecret`, `Fail` / `Try` (**the one failure
  recorder**, `GlassMiniMapBar.failures`, read by `/gmb failures`), `RegisterEvent` (reports
  throws and refusals), `W` (the real widget methods, see Collector), `IsBlizzardGlobal`
  (`issecurevariable`, *unmeasured*, reported by `/gmb scan` only), the Settings calls, and
  `MouseOverMenu` (UIDropDownMenu lists, LibUIDropDownMenu lists, the Retail `Menu` manager).
  No build is recorded or announced (#59): the client flags an outdated Interface by itself, and
  `LoadDB` drops the `seenBuild` an older version saved.
- **`Glass.lua`**: `GlassMiniMapBar.BuildGlass(preset)` makes this addon's instance of the
  material, **once, at `ADDON_LOADED`** (after Glass UI's answer), so **nothing may read
  `GlassMiniMapBar.Glass` at file scope**: `Bar.lua` and `Orb.lua` read it at call time. Presets:
  `pearl` (r11+), `clean`, `classic` (`New()` with no preset, our look before Pearl). A Pearl
  asked of an older LibGlass is `library-too-old`, a throwing `New` is `build-failed`. Both fall
  back to clean, as Glass UI's contract and Glass MiniMap have it, and to classic only if clean
  throws too. See **The glass material** below. `Media\` holds only our own textures (the orb's).
- **`Suite.lua`**: Glass UI's suite. At our `ADDON_LOADED`, `Suite.Start` asks
  `GlassUI.Suite.Theme` once per session, then builds the glass and `Report`s it.
  - Validation: `rawget` everywhere, `API == 1` exactly, `pcall` on every call, and we never
    read `GlassUIDB`. Anything absent, junk or throwing means our own look.
  - **Following** (`preset = "pearl"`): we build Pearl, and `SetMaterial`, `/gmb material` and
    the options refuse with "set in Glass UI". With both `Look` and `Body` present we also
    **apply the suite look**: `Suite.Applying()`, exposed publicly as `FollowsSuite()`.
  - **The look**: `Bar.Paint` paints the suite tint's `Suite.Body` numbers on the bar and the
    orbs. `tint` (or `classShade` × our class colour, at the built alpha, repainted at
    `PLAYER_ENTERING_WORLD`) and `wash` (× our `STYLE.wash`). Never the backing:
    `own.backing = true`. `GlassUI.Suite.LookChanged` repaints and re-reports.
  - **One tint driver at a time.** While applying, `SetGlassTint`'s colours are kept but not
    painted, and Glass MiniMap stops sending them once `FollowsSuite()` is true. The answer is
    settled at our `ADDON_LOADED`, before any addon's `PLAYER_LOGIN`.
- **`Orb.lua`**: the glass material on a circle, for round buttons (the launcher, and the
  collected buttons when the skin option is on). It's a masked tint + wash behind the icon, the
  icon enlarged to 70% and masked round, and `orb_dark` + `orb_rim` over it. It only **adds**
  regions and sets the button's gold ring and dark disc to alpha 0; `Unskin` restores both and the
  icon's size, points and mask. It never touches icon texcoords: LibDBIcon's `updateCoord` owns
  them. Skin state lives in a weak table keyed by button, never as fields on their frame.
  Textures come from **`Tools\make_orb_textures.py`** (ours), which imports the primitives of
  LibGlass's generator from the checkout and writes into our `Media\`. They're drawn from
  **`Orb.MEDIA`** (our folder), never `Glass.MEDIA` (the library's).
- **`Collector.lua`**: finds and takes the buttons (HidingBar's technique, streamlined):
  - A candidate is a **named**, unprotected, non-forbidden child of `Minimap` or
    `MinimapBackdrop`, square within 5 px, larger than 16 px, smaller than half the minimap, with
    an `OnClick`/`OnMouseUp`/`OnMouseDown` script on itself or a descendant. Blizzard names are
    skipped by the `IGNORE` list (HidingBar's Retail + Vanilla lists), plus patterns (GatherMate
    pins, our launcher, HidingBar's own buttons).
  - Sources: a scan at login, after 0, 2 and 10 s, and on **every bar open**; LibDBIcon's
    `LibDBIcon_IconCreated` callback; and `lib.objects` at startup for icons made before us.
  - **Grabbing** replaces `SetPoint`, `SetParent`, `SetScale`, `SetAlpha`, `SetSize`,
    `RegisterForDrag`, … on the button's **own table** with no-ops, so the owner (LibDBIcon moves
    its buttons on login and on drag) can't pull it back. The bar moves it through **`API.W`**, the
    Frame metatable's methods. `Show`/`Hide`/`SetShown`/`IsShown` record `entry.wanted` and
    schedule a relayout **for the next frame** (`Collector.Changed`, under `API.Try`): never do
    our work inside another addon's call, where a throw would surface in their code. The
    `IconCreated` callback defers the same way. An addon hiding its icon hides it from the bar.
    `SetScript`/`HookScript` refuse `OnDragStart`/`OnDragStop` (LibDBIcon re-sets them on
    `Refresh`/`Unlock`; its drag handler rewrites the owner's saved minimap position), and the
    existing drag scripts are cleared at grab. A grab that throws half-way is **rolled back**
    (overrides removed, parent, points and visibility restored). Alpha/translation
    animations on the button are stopped and their `Play` voided (LibDBIcon's mouseover fade).
    Drag is unregistered.
  - Clicks are heard on the **click targets**: the button itself when it has a click script,
    else its clickable descendants (a named frame whose child Button does the work). Each is
    hooked (`OnClick`, or `OnMouseUp`), and a click remembers its target. `Replay(name, mouse)`
    repeats that target (the first after a reload) with `Button:Click(mouse)` or its mouse
    scripts, and returns false when no handler actually ran.
  - `Scan(report)` builds the skipped-children report (and asks `issecurevariable`) only for
    `/gmb scan`; the scan on every bar open stays cheap.
  - **Nothing is secure**: protected frames are never grabbed, so all of it runs in combat.
- **`Bar.lua`**: the launcher (LibDataBroker object `GlassMiniMapBar`, type `data source`,
  registered with LibDBIcon into `db.minimap`) and the bar (`GlassMiniMapBarFrame`, strata
  `MEDIUM`, `Glass.Apply(..., "large")`). Layout is rows of `perRow` in reading order, buttons
  in the collector's order (`db.order` via
  `Collector.orderOf`, the only copy; the user's, then alphabetical), scaled to `buttonSize` from their own width, at `Glass.ContentLevel`. Direction `auto` opens
  toward the screen centre; extra lines also stack toward the centre (rows down from a top-half
  launcher, up from a bottom-half one; columns left from a right-half one), and the first line
  always sits level with the launcher. Screen halves are compared in UIParent units
  (`GetEffectiveScale`), since the launcher lives in the Minimap's scale. Closing: the mouse has been
  off the bar, launcher and any open menu for `hideDelay` seconds; in click mode also on a
  `GLOBAL_MOUSE_DOWN` elsewhere (registered only while open). The bar **grows out of the launcher** (a client-run Scale + Alpha animation from the
  launcher-side edge, squashed along its length only) and shrinks back on close; the frame hides
  on the shrink's `OnFinished`, and hovering the launcher mid-shrink grows it again (`animate`
  option). A left-click close sets `clickClosed`, so the cursor still resting on the launcher
  doesn't count as hovering back (cleared on leave/enter). Closing hides `GameTooltip` only if it
  belongs to the launcher or a bar button. **Last used** only counts while that button is in the
  bar (not hidden by the user or its addon). Launcher clicks: left toggles;
  right repeats the last used (option on) or opens the options; shift-right or middle always
  opens the options.
- **`Options.lua`**: the Options > AddOns canvas panel, built on first show from
  `UICheckButtonTemplate` / `UIPanelButtonTemplate` (measured present, porting guide "UI
  templates"). The buttons are a **dual list box**: Hidden | Shown in bar (in bar order), `>` /
  `<` between them, `Up` / `Down` beside the shown list, double-click to move across, mouse wheel
  to scroll (it may scroll away from the selection; a select or move brings it back into view,
  background refreshes never do). One rule decides "in the bar": `Collector.InBar` (wanted by its
  addon and not hidden by the user), shared by the bar, Up/Down and the arrow states.
  Plain textures and rows, no backdrop template (`SetBackdrop` isn't in the dump's widget list). Numbers use `-`/`+` steppers; `MinimalSliderWithSteppersTemplate` is also present
  if a slider is ever wanted.
  `Options.Refresh` is a no-op until the panel has been built.
- **`GlassMiniMapBar.lua`**: `GlassMiniMapBarDB` (see the header for keys), `LoadDB` (fills,
  repairs and clamps, never wipes), `Set`, `SetHidden`, `MoveButton` (swaps with the neighbouring
  button **in the bar**, `Collector.Movable`; names not collected this session keep their slot in
  the saved `order`), `Material` / `SetMaterial` (sparse: absent is Pearl), Glass UI's answer and
  the glass at `ADDON_LOADED`, startup at `PLAYER_LOGIN`, and
  `/gmb [options] | open | material [pearl|clean|classic] | suite | scan | failures | reset`.

## The glass material

The material is **LibGlass-1.0**, an embedded LibStub library (`..\LibGlass`,
github.com/Spotnick2/LibGlass, public, MIT) that every glass addon embeds. Its repo owns the code,
the panel textures, the generator (`Tools/make_textures.py`) and the write-up
(`docs/GLASS-MATERIAL.md`), and its `CLAUDE.md` holds the contract (the API, region fields and
texture names only grow; instances; upgrade rules).

- **Material changes are LibGlass PRs**, never edits here. A bug or a need found here goes on a
  LibGlass issue. Never edit `..\LibGlass` from this repo's session.
- **How it's embedded:** `.pkgmeta` externals put it in `Libs\LibGlass-1.0\` (the only supported
  path: `MEDIA` is derived from it), and the TOC loads its XML first. Only `Libs/LibGlass-1.0/` is
  gitignored (the other four libs are vendored). A dev copy comes from the LibGlass checkout
  through its own `Tools\deploy.ps1`, which `Tools\deploy.ps1` here calls first. The deploy takes
  LibGlass at its `.pkgmeta` pin (the shared `Use-LibAt.ps1`), or stops. `-SiblingLibs` takes
  `..\LibGlass` as it is. A set `$env:LIBGLASS` wins over both. The tests load `$env:LIBGLASS`, else `..\LibGlass`,
  and fail loudly without it.
- **The pin:** `.pkgmeta` pins a tag, **never `tag: latest`**. Bump it only in a release made
  anyway: players get library fixes earlier through whichever glass addon ships the newest copy
  (LibStub runs that one). CI reads the pin from `.pkgmeta` (`tests/fetch_libglass.sh`), tests
  against it, and asserts the zip's `Libs/LibGlass-1.0/` is exactly that commit's shipped files.
  `tests\run.ps1` and the deploy warn when the local checkout isn't at the pin.
- **`GlassMiniMapBar.Glass` is an instance**, built at `ADDON_LOADED` (`Glass.lua`): its `STYLE` (read by `Orb.lua` at build time) and
  setters are this addon's own. `Glass.MEDIA` resolves to the winning copy's `Media\`: use it
  only for library textures. Our own art uses `Orb.MEDIA`.
- **A wash is a gradient, and `SetAlpha` doesn't reach a gradient texture** on this client
  (LibGlass #47). Change a LibGlass surface's wash with `Glass.SetWash(g, peak)` (r7), and an
  orb's by repainting its gradient (`Orb.Paint`). `SetGlassTint`'s wash is a multiplier of
  `STYLE.wash`, as Glass UI's `Body.wash` is.
- **Colours passed to a glass bar's `SetStatusBarColor` must be plain** (the library's hook
  compares them): never a secret. We build no glass status bars today.

Forever is **Vanilla content running on Blizzard's Retail (Mainline) codebase**: assume the
Retail API. Advice that cites a TBC or Classic API is usually stale, and that includes
HidingBar's `-Vanilla.lua` and `-TBC.lua` files.

## References: read these before touching an unfamiliar API

- `C:\Projects\WoW\References\Docs\PORTING-TBC-TO-FOREVER.md` holds the canonical addon-agnostic field
  notes, measured on the live client. Treat them as fact. Other sessions edit this file, so
  write new addon-agnostic findings there, not into a copy here.
- `C:\Projects\WoW\References\Forever\api\forever-api-<version>.<build>.md`, the highest build, is
  the full API dump: functions, events,
  **widget methods** (the only list of those) and the `_G` walk. It proves a name exists, not
  that it works.
- In game: `/api search <name>`.
- `C:\Projects\WoW\References\Addons\MapMinimap\HidingBar` (`HidingBar\`, `HidingBar_Options\`) is
  the reference copy of HidingBar, this addon's model: check how it handles something before
  reinventing it. Update it only through the `wow-references` skill.

## Unmeasured, check in game first

1. ~~Which minimap children exist on Forever.~~ **Measured 2026-09-27 (70009):** the only
   named Blizzard children of `Minimap`/`MinimapBackdrop` are `MinimapBackdrop` and
   `ExpansionLandingPageMinimapButton`, both in `IGNORE`. All 8 of the owner's buttons were
   collected, nothing else. `issecurevariable` flagged both Blizzard names secure and our
   launcher (`LibDBIcon10_GlassMiniMapBar`) not. That's too few addon samples to make it the
   filter yet; the name list stays.
2. ~~The skin on each of the owner's buttons.~~ **Measured:** all 8 skin correctly, AltStable
   (hand-made) included. The bar reads as glass beside the minimap.
3. **Right-click menus from bar buttons** (DBM, Leatrix): the bar must stay open while the
   mouse is in the menu. `API.MouseOverMenu` covers the named list frames and `Menu`.
4. **Last used**: the replay clicks a button inside the *closed* (hidden) bar. Check that
   `Button:Click` fires on a hidden button, and where a handler that anchors a menu to `self`
   (DBM, Leatrix) puts it. If either is wrong, open the bar before replaying.
5. `Button:RegisterForDrag()` with no arguments (unregister): it's under `pcall`, and the drag
   scripts are cleared and guarded regardless, so a failure there is harmless.
6. **The grow animation** (Scale animation origin and `SetScaleFrom` on a frame with masked
   9-sliced regions): look for rim or mask artefacts while it plays.
7. ~~Textures: a client restart for new `orb_*.tga`.~~ **Measured elsewhere (GlassUnitFrames,
   LibGlass, GuildSpy #97 on 2026-11-16):** `/reload` loads everything a deploy brings: new
   textures, TOC changes, a brand-new addon folder (porting guide §5).
8. ~~The LibGlass migration.~~ **Measured 2026-10-04 (PR #14, deploy + `/reload`):** the bar and
   the orbs look as before (panel textures from `Libs\LibGlass-1.0\Media`, orbs from our
   `Media\`), no errors, and the bar and options panel agree on which buttons show.
9. **Glass UI's suite** (#37): with Glass UI following, the bar and orbs are Pearl and change
   live with the suite tint (clear, smoked, class); Glass UI's card reads "Following (Pearl)"
   with "its own backing"; Glass MiniMap's drawer no longer tints the bar. Follow off and
   `/reload`: our own material comes back. The options' Glass row fits beside Layout. A tint
   change in combat: nothing blocked.

## Toolchain and commands

There's no build system. The Lua 5.1 toolchain is at `C:\Program Files (x86)\Lua\5.1\`
(`lua.exe`, `luac.exe`). Use it, not a newer Lua that may be first on `PATH`.

```powershell
pwsh tests\run.ps1                                                    # luac -p on the TOC's .lua files + every tests\test_*.lua
& 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_collector.lua  # one test, run from the repo root
pwsh Tools\deploy.ps1                                                 # -> AddOns\GlassMiniMapBar (LibGlass at its pin, TOC files, Libs, Media)
pwsh Tools\deploy.ps1 -SiblingLibs                                    # ...with ..\LibGlass as it is (unless $env:LIBGLASS is set)
python Tools\make_orb_textures.py                                     # regenerate Media\orb_*.tga (needs the LibGlass checkout)
bash tests/fetch_libglass.sh <new-dir>                                # clone LibGlass at the .pkgmeta pin (then $env:LIBGLASS=<new-dir>)
```

The tests and the texture script find LibGlass at `$env:LIBGLASS`, else `..\LibGlass`. To test at the
pin: `pwsh C:\Projects\WoW\References\Tools\Use-LibAt.ps1 -Repo . -Pin -Run 'pwsh -NoProfile -File tests/run.ps1'`.

- Default AddOns path: `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns`
  (`-AddOnsPath` to override).
- Deploy rewrites `## Version: @project-version@` to `dev` in the deployed copy only. Never
  commit a literal version over that token.
- In game: `/console scriptErrors 1`, then `/reload`. Check the AddOns list shows the addon
  enabled and **not flagged out of date**. `/reload` is enough for any deploy, a brand-new addon
  folder included (porting guide §5); a full client exit only to test persistence.
- **HidingBar must be disabled** while this runs: both grab the same buttons and would fight
  over them.

## Addon basics

- One plain `GlassMiniMapBar.toc`, `## Interface: 16001` (**`11601` is a transposed-digit bug**).
- One global namespace table, `GlassMiniMapBar`. Every file starts
  `GlassMiniMapBar = GlassMiniMapBar or {}`.
- Don't copy a shared library's functions into locals (`local F = lib.F`): a newer embedded copy
  upgrades the table in place. `Bar.lua` calls `LibStub(...)` each time for the same reason.
- Keep a `_test` seam table at the bottom of a file to expose internals to tests. Don't promote
  internals to globals.

## At an Interface bump

A new build with the same Interface needs nothing here, unless an `[upstream]` issue names an API
this addon uses (root `CLAUDE.md`). A new `## Interface:` is the full check:
1. The TOC's `## Interface:`, and `tests\kit.pin` to that build's data. Run the tests.
2. In game: `/gmb scan` lists the owner's buttons and no Blizzard child of the minimap (item 1 of
   "Unmeasured, check in game first").
3. In game: the bar's glass, the orb on the buttons, the layout and the AddOns compartment.

## Testing

The test scaffolding is WowTestKit (`C:\Projects\WoW\WowTestKit`; its README is the reference)
at the commit and client build `tests\kit.pin` names. `tests\run.ps1` puts that commit in
`%LOCALAPPDATA%\WowTestKit\<sha>` and hands off to the kit's runner; CI fetches it with
`tests\fetch_kit.sh`. `tests\kit.lua`, `kit.ps1` and `fetch_kit.sh` are the kit's bootstrap
copies: never edit them here. A kit need is an issue on the kit, worked around in
`tests\wow_stubs.lua` with a `-- WowTestKit #N:` comment meanwhile. `tests\run.ps1 -KitDev`
runs against the `..\WowTestKit` working copy instead of the pin.

On top of the kit: `tests\wow_stubs.lua` (this addon's client APIs, Minimap and the
compartment, the fake libraries and Glass UI, driven through `WoW`), `tests\harness.lua`
(`loadAddon` / `launcher` / `bar` / `entry`; `check` / `eq` / `done` are the kit's).

- **The stub is an allowlist**, with strict globals (`Kit.strict`). Before stubbing a global,
  confirm it's in the dump and copy its signature.
- The widget metatable's `__index` must be a real method **table** (not a function), because the
  addon calls `getmetatable(CreateFrame("Frame")).__index.SetPoint(btn, ...)`. The kit's is one
  since API 2 (WowTestKit #7), so the stub no longer wraps it.
- The pin's `build` is only the kit's data to test against. It moves at an Interface bump, or for
  a name that needs a newer build's data.
- `loadAddon` loads the TOC the client's way: the LibGlass XML's scripts from the checkout (the
  real LibStub included, fresh each session), then the addon files. The vendored `Libs\` aren't
  loaded: `WoW.installFakeLibs` registers a fake LibDataBroker and a fake LibDBIcon
  (`WoW.LDBI()`) into that LibStub, whose `Register` makes a button like the real one (border 136430, background
  136467, icon) and fires `LibDBIcon_IconCreated`. `WoW.MinimapButton{...}` makes a hand-made one.
- Event names are validated against the pinned build's list. `test_methods.lua` checks every
  `Type:Method` called against that build's widget methods (`Kit.checkMethods`), with a floor on
  the count recorded, and must keep exercising every handler.
- `done()` fails on a stray `|` in any printed line: the client reads `|x` as an escape. Write
  `||` for a literal one (#45).
- `WoW.mouseOver[frame] = true` drives `IsMouseOver`; `WoW.tick(s)` runs `OnUpdate`.
- **Mutation-test a new test**: break the behaviour and confirm it goes red.
- Offline tests can't cover rendering, real minimap children, or other addons' handlers.

## Workflow (sibling conventions)

- Issue → branch off `main` → PR with `Closes #N` → review → squash-merge. **The owner merges,
  closes PRs and launches reviews.** Never commit to `main`, never `gh pr merge`. Commit or push
  only when asked. Before committing, `pwsh tests\run.ps1` must be green.
- Adversarial review goes through `/codex-consult` (`.claude/skills/codex-consult/`), launched
  by the owner, with Fable as the fallback. Verify its claims before acting, and push back on
  complexity for a single-owner addon.
- Releases: see **Releasing** below.

## Releasing

The shared guide is `C:\Projects\WoW\References\Docs\RELEASING.md`. A tag publishes three times:
- **CurseForge** (project 1715522, `glass-minimap-bar`) builds from the repository webhook,
  reading `.pkgmeta`, and publishes `CHANGELOG.md` as the release notes.
- **GitHub Releases** and **Wago** (project `vNAW5gKo`, the TOC's `X-Wago-ID`) get CI's own zip:
  the `release` and `wago` jobs of `package-check.yml` (the guide's templates), on a tag, after
  `check`. Their notes are the tag's `CHANGELOG.md` section (`tests/release_files.sh`, copied
  unchanged from the template). Wago needs the `WAGO_API_TOKEN` repo secret (set). A failed
  target is published again from Actions > Run workflow, from `main`, with the tag.

The README is the GitHub page, with absolute links and images, and it must keep its opening line:
**"If you want more, use HidingBar"**, linking `https://www.curseforge.com/wow/addons/hidingbar`.
`README.curseforge.md` is the CurseForge and Wago description, **untracked** (`.git/info/exclude`,
and `.pkgmeta` ignores it): the owner pastes it, and its images use CurseForge's own
`media.forgecdn.net` URLs. Screenshots live in `docs/screenshots/`, cropped so no character,
realm or guild name shows.

1. **Every tag needs a `CHANGELOG.md` entry, committed before the tag is pushed.** A tag without
   one publishes the whole file again (`manual-changelog` uploads all of `CHANGELOG.md`), topped
   by the previous version's heading, as if those were the new release's notes. Add `## vX.Y.Z - <date>` at the top, written for
   players (what changed for them, not the diff). Anything that behaves differently after
   updating gets its own heading.
2. **A release tag (`vX.Y.Z`, not an alpha or beta) updates both READMEs** in its prep PR
   (RELEASING.md §3): `README.md` and the untracked `README.curseforge.md` describe what this
   release does (new features, commands, options, changed limits, screenshots), and nothing it
   no longer does. Say in the PR whether `README.curseforge.md` changed: the owner pastes it into
   CurseForge and Wago after the release.
3. Merge through a PR, then tag `main`: `git tag v1.0.0 && git push origin v1.0.0`.
   Push **that tag only**, never `--tags`: every tag that reaches GitHub is a CurseForge release.
4. The release type comes from the **tag name**: `alpha` / `beta` → that channel, anything else →
   Release. It's a distribution channel, not a stability claim: CurseForge users are on Release
   by default, so a beta tag holds the build back from them. The game client being in beta is
   not a reason to tag beta.
5. **Check the published zip by hand**: `GlassMiniMapBar/` with the TOC's files, `Libs\` (the
   four vendored libs, three of them with their `LICENSE.txt`, and `Libs\LibGlass-1.0\` with only its XML, `LibGlass.lua`,
   `LibStub\LibStub.lua`, `LICENSE` and `Media\*.tga`), `Media\` (the four `orb_*`) and
   `LICENSE`, nothing else. CI (`.github/workflows/package-check.yml`) proves the BigWigs
   packager's zip has that shape, but CurseForge's own packager builds the release and doesn't
   always behave the same (Priestly measured it ignoring an embedded library's `.pkgmeta`).
   Also check the tag's Actions run (`check`, `release`, `wago` green), the GitHub release (the
   zip and `release.json`), and Wago's Releases tab (game version `1.60.1`).

- `LICENSE` ships in the zip on purpose: GPLv3 requires it. Don't add it to `.pkgmeta`'s ignore.
- The four HidingBar-era libraries are committed under `Libs\`, not `.pkgmeta` externals, so the
  tests, the deploy script and the release all use the same files. LibGlass-1.0 is the one
  external (see **The glass material**).

## Conventions

- **Right-size for a single maintainer.** Do the simplest thing that works, with no speculative
  abstraction or config. HidingBar has ~60 options; this addon should stay near ten.
- **Measured beats reasoned.** If a claim about the client can be checked in game, check it.
- Match the surrounding code's idiom. Keep pure refactors in their own commit.

## Consulting Codex

The shared `codex-consult` skill (user level) has the invocation and the gotchas. For this repo:

For GlassUnitFrames, good things to hand Codex:
- anything that touches a secret value (health, power, cast timing, heal prediction), or that
  does arithmetic, comparison or string work near one;
- secure unit buttons and `RegisterUnitWatch`, and whatever combat lockdown defers;
- the party/raid header approach;
- the render-cost budget of the glass layers (texture count, `OnUpdate` / animation use);
- any plan that grows scope back toward full Shadowed Unit Frames.

**Always hand it `CLAUDE.md` alongside the diff or plan**, plus
`C:/Projects/WoW/References/Docs/PORTING-TBC-TO-FOREVER.md` and any `docs/` probe results. Those findings
were measured on the live client. Without them, a cold reviewer argues from Classic-era or Retail
behaviour that doesn't hold here: that auras throw for the whole group in combat, that secure
snippets and state drivers are broken, that some unit numbers are secret.
`C:/Projects/WoW/References/Forever/api/forever-api-<version>.<build>.md` (take the highest build) is the full API surface when a question
turns on whether something exists. The reference addons are
`C:/Projects/WoW/References/Addons/UnitFrames/ShadowedUnitFrames` (upstream) and
`C:/Projects/WoW/References/Addons/UnitFrames/DinoUnitFrames-Forever` (its Forever port).
