# Studli icons

59 custom SVG assets on a 24-unit grid with 1.8-unit rounded ink outlines. No external icon pack. Selected navigation states share their base silhouette; Search uses a heavier open lens.

## Regenerate

From the repository root:

```powershell
node studli-icons/generate_icons.js
node tool/generate_brand.js
flutter test --no-pub tool/render_icon.dart
flutter test --no-pub tool/render_icon_sheet.dart
```

The icon generator writes matching assets to assets/icons/ and studli-icons/svg/ and derives Android widget book, search, edit, check and plus resources from those same paths. The brand generator owns the SVG/JSON logo layers, adaptive foreground, notification silhouette and separately padded themed launcher layer. Render tools update legacy launcher PNGs and both contact sheets.

## Use

AppIcon and AppIconButton use AppIcons/kIconAsset in lib/ui/app_icon.dart. Render at 20, 24 or 28 logical pixels. Buttons retain 48-pixel targets when list stars draw at 20 pixels. SketchIcon/SketchButton provide semantic aliases for the same assets.

- Chevrons: internal navigation; down chevron: disclosure.
- Northeast arrow: external destination.
- Three linked nodes: share; folder with arrow: move; pencil: edit.
- Tray with up/down arrow: save/restore local backup.
- Circular arrows: refresh; bent return arrow: undo.
- Lock: privacy/password protection; book with down arrow: offline library.
- Highlighter: highlighting only. Motion, haptics, lighter effects, person, Classroom, copy, bullets and numbering have dedicated symbols.

Use theme ink. Keep semantic labels on controls and exclude the SVG itself from semantics. Mirror logical previous/next/back in RTL; disclosure-down, external and share remain unchanged. Delete body/lid are animation parts. The paperclip remains available for attachments; unused selected Add was removed.
