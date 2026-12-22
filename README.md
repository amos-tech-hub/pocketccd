# Aurel

Aurel is an iPhone camera for RAW, film and CCD looks. The local project is **1.2.1 (4)** and supports iOS 17+. PocketCCD remains the Xcode project and scheme name. See the [implementation status](docs/IMPLEMENTATION_STATUS.md), [product specification](docs/PRODUCT_SPEC.md) and [store materials](store/README.md).

## Included

- RAW capture on supported hardware, Display P3 rendering, 24P CINE, shareable film recipe cards and EXIF frames
- Live camera preview
- Front/back camera switching
- On/off/auto flash, cycled directly from the camera HUD
- 22 classic bodies, including five free bodies: A70, IX8, X100, GR3 and G200
- Tap-to-focus with a visible focus reticle
- Pinch-to-zoom with an on-screen zoom readout
- Exposure compensation from -2 to +2 EV
- 3-second and 10-second self-timer with full-screen countdown
- 4:3, 1:1, and 16:9 capture ratios with matching output crop
- Optional rule-of-thirds composition grid
- Persistent grid, date-stamp, and aspect-ratio preferences
- Optional date stamp
- Photo import through `PhotosPicker`
- Add-only photo library saving
- CCD-style highlight bloom, sensor grain, shutter flash, and haptic feedback
- Real-time Core Image look preview at a frame-rate-conscious 24 fps
- Automatic device-aware 0.5×, 1×, and telephoto lens selection
- Manual ISO and shutter-speed controls with automatic device clamping
- Manual 3000–8000K white balance plus an auto-white-balance reset
- Optional automatic saving with add-only Photos permission
- Result-screen save progress, success state, retry messaging, and system sharing
- Mirrored front-camera live preview with orientation-aware frame processing
- In-app eight-scene imaging benchmark with guided capture overlays
- Persistent calibration records containing lens, exposure, ISO, shutter, white balance, and image metrics
- CSV benchmark report export containing only Pocket CCD captures, for offline fitting and regression review
- Two-second Pocket Moment capture with CCD-rendered video, local best-frame selection, and photo/video/Live Photo output
- Per-camera Pocket Roll color consistency, diagnosis-driven non-destructive rescue, and automatic 9:16 day videos
- Roll titles, per-photo notes, and merge-safe local backup export/restore

## Run

Open `PocketCCD.xcodeproj`, select a development team, and run on a physical iPhone. The Simulator has no usable camera feed.

Tap the viewfinder to focus, pinch it to zoom, and use the sun slider to compensate exposure before taking a photo.
Use the labeled controls above the viewfinder to change flash, timer, and capture ratio. The settings button contains persistent viewfinder options.
Use the lens readout beside the shutter to switch among the physical cameras available on the current iPhone. Manual exposure and white balance live in Camera Setup; unsupported values are safely clamped to the active camera format.

## Validation goal

Use the controlled eight-scene matrix in [`Research/CompetitiveImagingBenchmark.md`](Research/CompetitiveImagingBenchmark.md). Capture three repetitions per cell across daylight, indoor direct flash, night, and skin-tone scenes; keep only looks that remain distinguishable without labels and stay inside their clipping, color-balance, saturation, black-floor, and sharpness tolerances.

Analyze owned JPEG/PNG/HEIC fixtures without third-party dependencies:

```sh
CLANG_MODULE_CACHE_PATH=/tmp/PocketCCDClangCache \
SWIFT_MODULECACHE_PATH=/tmp/PocketCCDSwiftCache \
xcrun swift Research/analyze_samples.swift Research/Samples/pocketccd Research/Samples/face-rois.csv
```

The ROI CSV is optional. Copy `Research/face-rois.example.csv` and record one
normalized top-left-origin face rectangle per matched image when evaluating skin
tone and flash clipping.

For on-device collection, open **Camera Setup → Pocket Lab → Imaging benchmark**, select one D01–S02 scene, return to the camera, and take three repetitions. Aurel records the active scene automatically and can export the resulting CSV from the benchmark screen. The lab accepts no competitor images: ProCCD and other reference captures remain in the development-only offline analysis workflow.

## Photo sharing

Use the result screen to save the rendered image to Photos or share it through the system share sheet. The Instagram Stories shortcut depends on the destination app and Instagram app ID configuration. See [SocialSharing.swift](Sources/Features/Roll/SocialSharing.swift).
