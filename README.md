<p align="center">
  <img src="assets/branding/surfeye_logo.png" alt="SurfEye" width="320">
</p>

# SurfEye 2.0

A Flutter app that measures the **contact angle** of a water drop on a surface from a photo, fully offline on the phone.

## Features

- **Capture or upload** a side-view photo of a sessile drop.
- **Mark the drop area**: the baseline is placed automatically, even on shiny surfaces (aluminium, acrylic) where the drop's reflection hides it.
- **Confirm before measuring**: check the live fitted ellipse, baseline and tangents, and adjust them by hand if needed.
- **Accurate fitting**: RANSAC circle, ellipse and Young–Laplace drop-shape fits, with sub-pixel edges.
- **Results**: left and right angles, surface class, Bond number, size, tilt and sample reference range.
- **Greyscale everywhere**: photos are shown and stored in greyscale, exactly what the analysis sees.
- **Save to device**: export the result cropped to the drop, with the measurement overlay and a SurfEye watermark.
- **Samples, history and comparison**: group measurements by sample and compare their averages.
- **Screen rotation**: auto, upright or upside down, for a phone mounted on the rig.

## How it works

The measurement engine is written in (`lib/engine/`). It runs on the device in a background isolate.

## Run

```powershell
flutter pub get
```

```powershell
flutter run
```
## Credits
SurfEye Team
## License
Licensed under the [Apache License 2.0](LICENSE). SurfEye has been a registered work (HKI, DJKI) since version 1.0 (EC002026179003, 21 September 2026). See [NOTICE](NOTICE).
