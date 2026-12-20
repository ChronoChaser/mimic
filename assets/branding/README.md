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
