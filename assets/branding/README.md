# Mimic branding

The files in this directory come from the `mimic-chest-kit` artwork bundle and
replace the previous gold chest mark. They are the application's visual identity
and are not third-party dependencies.

- `app-icon.svg` — application-icon source.
- `app-icon-1024.png` — 1024 px export used to produce platform icons.
- `app-icon-256.png` — runtime window icon embedded in the Qt resource bundle.
- `app-icon.ico` — Windows icon compiled into `mimic.exe`.
- `app-icon.icns` — macOS bundle icon generated from the kit's 16–1024 px PNG
  exports.
- `chest-mark.svg` / `chest-mark.png` — standalone chest mark used for compact
  in-app branding and the example-scene tile.
- `logo-on-dark.svg` / `logo-on-dark.png` — horizontal logo for the dark UI,
  used by the top bar, Welcome, and About surfaces.

The app is dark-only, so the light-background logo variant and the monochrome
mark from the kit are intentionally not bundled.

`app-icon.icns` was generated from the PNG sizes with an ICNS table of contents
and includes `icp4`–`icp6`, `ic07`–`ic10`, and the Retina `ic11`–`ic14` slots.
Regenerate it from an iconset with macOS `iconutil` or from the kit's PNGs if
the icon artwork changes.

## Whack

[Whack's companion kit](whack/) uses a purple spellbook with a gold clasp, a
mint keyframe motif and a geometric W. The shared top bar and welcome card
select the horizontal wordmark and the standalone mark by application name.

![Whack icon](whack/app-icon-256.png)

The editable master is [spellbook-mark.svg](whack/spellbook-mark.svg). The
wordmark paths and the rounded application tile are in
[whack_brand.py](../../scripts/whack_brand.py). Run
`python3 scripts/whack_brand.py` with ImageMagick 7 and its RSVG delegate to
rebuild the SVG lockups, transparent PNGs, 16–256 px Windows ICO and 16–1024 px
macOS ICNS. The exported files are checked in. No artwork tools are needed
for a normal build.
