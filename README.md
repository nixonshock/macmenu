# MacMenu

A vault for the macOS menu bar. One status item — a double chevron pointing down —
and everything you stash lives under it.

```
      ⌄
      ⌄   ← click here
 ┌───────────────────┐
 │ Vault          + ⚙ │
 │  ▢   ▢   ▢   ▢    │
 │  ▢   ▢   ▢   ▢    │
 │ ───────────────── │
 │ > terminal command │
 │ click the icon to reopen · esc │
 └───────────────────┘
```

## What it does

- Click the double chevron → a panel drops **under the icon**, aligned to it and clamped
  to the screen it is on.
- The vault holds apps, links, folders and shell commands. Click a tile to launch it.
- Opt-in hover reveal (off by default), auto-close after launching, labels on/off.
- Esc or a click anywhere else closes it. Right-click the icon for Settings and Quit.
- Vault contents live in `~/Library/Application Support/MacMenu/vault.json`.

## Install

1. Download `MacMenu.zip` from the latest release and unzip it.
2. Drag `MacMenu.app` to `/Applications`.
3. First launch: right-click → **Open** (the build is ad-hoc signed, not notarized).
4. Click the ⌄⌄ icon → **Settings…** → add your items.

## Design notes

- Hand-rolled `NSStatusItem`, not SwiftUI `MenuBarExtra` — `MenuBarExtra` tears the status
  item down when its label is re-evaluated.
- The panel is a borderless `.nonactivatingPanel` at `.statusBar` level, not an
  `NSPopover`: a popover gets clipped under the menu bar on short screens and cannot be
  positioned by us.
- macOS 27 rewrote the menu bar into a single window owned by `MenuBarAgent`, so the old
  "inflate a separator status item to push other icons off-screen" trick no longer covers
  a full bar. MacMenu v1 keeps its own items in the panel and leaves other apps' icons to
  Apple's own `«` overflow.
- Phase 2 (not in v1): read other apps' status-item menus through the Accessibility API
  and mirror them inside this panel, so their real menus are reachable from one icon.

## Build

CI only — there is no Mac compiler here:

```bash
git push        # builds on macos-latest
git tag v0.1.0 && git push origin v0.1.0   # publishes MacMenu.zip
```
