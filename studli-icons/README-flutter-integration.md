# Studli icon pack v1

40 SVGs in `svg/` (44 KB total, largest 2.9 KB). 24x24 grid, one 1.8 px constant weight, round caps and joins, filled paths only, single colour via `currentColor`.

## Files
- 28 pack icons: about, add, attach, back, backup, checklist, close, delete, delete-body, delete-lid, done, folder, image, library, marker, more, note, open, pdf, private, reminder, restore, search, settings, sort, star, star-filled, text, theme
- 7 redrawn Flutter built-ins (same family): eye, eye-off, arrows-v, arrows-h, chevron-left, chevron-right, minus (zoom plus = `add`)
- 4 active states for the nav: library-active, search-active, add-active, settings-active (favorites active = `star-filled`)

## Codex prompt (copy-paste)

Replace every icon in Studli with the new SVG pack in `assets/icons/` (copy the `svg/` folder there, register it in pubspec.yaml, add `flutter_svg`).

1. Create `lib/ui/app_icon.dart` with an `enum AppIcons` (one value per file name, camelCase) and a widget `AppIcon(AppIcons icon, {double size = 24, Color? color})` that renders `SvgPicture.asset('assets/icons/<name>.svg', width: size, height: size, colorFilter: ColorFilter.mode(color ?? IconTheme.of(context).color ?? ink, BlendMode.srcIn))`. Default colour follows the theme ink (#111111 light, #F1EFE9 dark).
2. Inventory every icon currently used (screen, size, old icon) and swap each for its pack equivalent. Mapping: Material eye / visibility_off -> eye / eye-off; PDF scroll direction up-down / left-right -> arrows-v / arrows-h; image viewer left/right chevrons -> chevron-left / chevron-right; PDF zoom minus / plus -> minus / add. Anything with no match: list it, do not guess.
3. Bottom nav (near-black capsule, icons only): Library, Search, Add, Favorites, Settings. Icon colour is #F1EFE9 in both themes. Inactive uses the outline files; active swaps to `library-active`, `search-active`, `add-active`, `star-filled`, `settings-active` with a 140 ms cross-fade (AnimatedSwitcher + FadeTransition). Add is drawn at 28 px, the rest at 24 px. Keep tap targets at least 48x48.
4. Tap micro-animation on nav icons: scale 1.0 -> 0.86 on press-down, back to 1.0 with `Curves.easeOutBack` over 220 ms on release. Skip it when `MediaQuery.disableAnimations` is true.
5. Animated delete button: stack `delete-body` and `delete-lid` at the same size. The lid rotates about its left end (pivot at x=4, y=6.7 on the 24 grid, i.e. Alignment(-0.67, -0.44)), about -22 degrees with easeOutBack, then settles. The body does a 2 px squash. Reduced motion: no rotation, swap the colour only.
6. Do not recolour icons with gradients, shadows or blur. Do not add strokes to the SVGs in code.
7. Report which screens you changed and anything that did not map. Run `flutter analyze` and show a screenshot of the nav in light and dark.

## Notes
- `generate_icons.js` is the generator (Node, no dependencies): edit geometry there and rerun `node generate_icons.js`.
- v2.1: add-active rebuilt (single plus cut-out), restore redrawn with a solid head, dead-true orthogonals, tucked joins, lighter dots, relaid-out PDF label, symmetric eye-off.
- v1 used a rough pen taper and wobble; it read as sloppy at icon size, so v2 is clean and even. The hand feel now comes from the geometry only (slightly rounded corners, optical balance).
