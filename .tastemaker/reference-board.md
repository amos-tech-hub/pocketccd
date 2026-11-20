# PocketCCD reference board

Updated: 2026-11-14
Mode: Operate
Design read: A single-purpose camera for casual nostalgic photography, with a compact-camera hardware lane and an on-device memory layer.
Dials: variance 5, motion 3, density 7, art direction 8
Sourcing: viewed via current App Store search on 2026-11-13

## Quality bar

- [Dazz Cam](https://apps.apple.com/us/app/dazz-cam-vintage-camera/id1422471180): one-tap capture remains the center even with a very broad camera catalog.
- Dazz Cam US storefront, viewed 2026-11-14: camera silhouettes and finished photographs carry more identity than settings chrome; the camera catalog reads as collectible objects rather than filter names.
- [CCD CAM](https://apps.apple.com/us/app/ccd-cam-digital-dazz-cam/id1614992274), viewed 2026-11-14: strong CCD positioning and simple exposure/vignette/blur controls, but reviews expose missing guidance and lost metadata as anti-patterns.
- [OldRoll](https://apps.apple.com/us/app/oldroll-vintage-film-camera/id1570093460): camera identity is expressed through physical-object cues, not a generic editor shell.
- [mood.camera](https://apps.apple.com/us/app/mood-camera/id6472954208): a strong point-and-shoot promise and restrained post-capture workflow can feel premium without feature overload.

## Borrow

- Palette and material: early-2000s compact cameras -> near-black olive plastic, warm status ink, hairline seams.
- Type and hierarchy: physical camera displays -> monospaced values, short state labels, photograph first.
- Layout: native iOS Camera -> stable reachable shutter, direct viewfinder gestures, immediate capture feedback.
- Interaction: Dazz Cam and mood.camera -> the main shooting loop remains one tap; advanced controls stay available without occupying the default view.
- Camera identity: Dazz Cam -> give each Pocket camera a recognizable silhouette, status accent, and output signature without copying proprietary shells.
- Memory layer: physical contact sheets and film sleeves -> numbered exposures, roll progress, restrained metadata.

## Avoid

- Generic social-photo editor dashboards.
- Floating translucent cards over the viewfinder.
- Decorative camera skeuomorphism that reduces useful preview area.
- A catalog of hundreds of nearly interchangeable filters.
- Advanced features hidden behind developer terminology.
- A plain text segmented control that makes three cameras feel like three interchangeable filters.

## Direction contract

- Thesis: PocketCCD should feel like owning 3 small cameras, not browsing a filter collection.
- First viewport: live photograph, compact status controls, camera selector, physical shutter.
- System: native SwiftUI and SF Symbols, custom flat camera chrome, amber only for selected/action state.
- Risk: surfacing every implemented feature at once would turn the camera into a cockpit; secondary modes need clear named destinations.
