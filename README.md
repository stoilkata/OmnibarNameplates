# OmniBar Nameplates

Lightweight addon that attaches OmniBar arena anchors to enemy arena nameplates.

## What it does

- Re-parents `OmniBar1Anchor` to `OmniBar5Anchor` onto arena enemy nameplates (`arena1`-`arena5`).
- Only activates in arena instances.
- Restores original OmniBar anchor positions when you leave arena.
- Provides a small config window to adjust attach direction and offsets.
- Includes a live preview with draggable anchor for quick positioning.

## Usage

- Enter an arena match; anchors will automatically snap to enemy nameplates.
- Open settings with either slash command:
  - `/obnp`
  - `/omnibarnp`

### Config options

- **Direction**: `Up`, `Down`, `Left`, `Right`
- **Offset X**: horizontal offset (`-100` to `100`)
- **Offset Y**: vertical offset (`-100` to `100`)
- **Reset Defaults**: restores:
  - Direction: `Down`
  - Offset X: `0`
  - Offset Y: `0`

## Notes

- This addon depends on OmniBar; it only repositions existing OmniBar anchors.
- Behavior is arena-focused and intentionally minimal.
- Settings are saved in `OmniBarNameplatesDB`.

## Version

- Addon version: `1.0.0`
