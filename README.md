<img src="store/feature_graphic_1024x500.png" alt="Marjan: Monsoon Run">

# Marjan: Monsoon Run

An original, offline open world driving game for Android and iOS, built in Flutter with native 3D (`flutter_scene`). Walk, drive, race and outrun the wardens across a monsoon island port, and win back the Khan & Daughter garage.

**[Website](https://sameer348.github.io/Marjan-Moonsoon-Run/)** | **[Download the Android APK](https://github.com/Sameer348/Marjan-Moonsoon-Run/releases/latest/download/Marjan-Monsoon-Run.apk)** | **[Privacy policy](https://sameer348.github.io/Marjan-Moonsoon-Run/privacy.html)**

| | |
|---|---|
| ![Outrunning two warden jeeps at sunset](docs/img/1-chase.jpg) | ![Rain over Glasswater at night](docs/img/6-monsoon.jpg) |
| ![Facing the Ledger's collectors](docs/img/5-brawl.jpg) | ![A bike taking off from a ramp](docs/img/4-stunt.jpg) |

- 12 story missions, endless courier runs, 7 vehicles, 5 districts, 20 hidden lanterns
- Live traffic, day and night, monsoon rain, and wardens who only know where they last saw you
- No ads, no purchases, no accounts, no data collected

| | |
|---|---|
| Package name / bundle ID | `com.marjan.openworld.drivinggame` |
| Category | Games: Action, Racing |
| Store texts, captions and images | [store/STORE_LISTING.md](store/STORE_LISTING.md) |

## Build it

```
flutter run                                     # play
flutter test                                    # rules, menus, and a bot that finishes all 12 missions
flutter build apk --release --target-platform android-arm64
flutter run -t tool/demo.dart --dart-define=JOB=2   # watch the bot play on a device
```

Release signing reads `android/key.properties`, which is not in this repository. Without it the build is debug-signed.

`lib/sim` holds the game rules (pure Dart), `lib/render` draws them, `lib/ui` is HUD and menus. The models are built in code, every sound is synthesised by `tool/make_audio.py`, and the icon and store images come from `tool/make_icon.py`, `tool/shots.dart` and `tool/make_store.py`.
