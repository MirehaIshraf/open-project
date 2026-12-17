# Bucket

A living bucket for plans, work and ideas. Every plan is a ball with a face.
Tilt it, throw it, hold it until it flies off and becomes a star.

## On a phone

```
flutter build apk --release --target-platform android-arm64
```

## In a browser

```
dart run tool/web.dart
```

This builds Bucket and serves it at <http://localhost:8765>, to this computer
only. `--serve` skips the build, and `--build` only builds.

Use the script instead of `flutter build web`: it also adds the fonts that a
browser needs, which phones already have.

| Mouse and keys | |
| --- | --- |
| Click a ball | open it |
| Hold a ball | finish it |
| Drag a ball | throw it, even out of the bucket |
| Click the robot | annoy it |
| Drag the glass, or ← → | tilt the bucket |
| ↑ | turn it upside down |
| Space | let the bucket pick one |
| N, S, L | new plan, sketch, list |
| Esc | go back |

Plans live in that browser, on that computer. Clearing its site data deletes
them. They are not shared with the phone, and alarms ring only on the phone.

## Where things are

- `lib/vault.dart` is the only way to saved files: a folder on phones
  (`vault_io.dart`), the browser's database on the web (`vault_web.dart`).
- `lib/world.dart` moves the balls, `lib/bucket_view.dart` draws the scene.
- `lib/robot.dart` is the mind of the robot that brings balls back, with one
  small script for each trick. `lib/robot_words.dart` is what it says, and
  `lib/robot_art.dart` is how it looks.
- `lib/bucket_art.dart` is the bucket, `lib/workshop.dart` what stands beside it
  in a wide window.
- `web/offline.js` lets the page open without a connection.

`flutter test` runs the tests.
