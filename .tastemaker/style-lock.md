# PocketCCD style lock

## Direction

- Surface: dense, single-purpose camera app shell for nostalgic photography.
- Approved mix: B full-bleed viewfinder as the interaction skeleton, C paper/contact-sheet treatment for results and Pocket Roll, A amber CCD telemetry for active state.
- Thesis: a compact early-2000s consumer CCD camera translated into native iOS controls.
- First viewport: the photograph dominates; controls read like labeled hardware, not floating glass cards.
- System: native SwiftUI and SF Symbols, with custom camera chrome.
- Risk: too many controls competing with the viewfinder; secondary preferences stay in a sheet.

## Reference intelligence

- Reference board: `.tastemaker/reference-board.md`, current App Store sources viewed 2026-11-13.
- Design read: consumer camera app, mode Operate, compact-camera hardware plus darkroom memory lane.
- Dials: variance 5, motion 3, density 7, art direction 8.
- Quality bar: Dazz Cam for one-tap breadth, OldRoll for object character, mood.camera for focused point-and-shoot restraint.
- Foundation: native SwiftUI and SF Symbols; web component registries do not apply to this stack.

## Color contract

- Background: black.
- Panel: near-black olive `#131412`.
- Primary ink: warm off-white `#E6E6E0`.
- Muted ink: neutral grey `#949494`.
- Accent: warm amber `#F0AD3D`, reserved for selected state and countdown.
- Record state: red `#EB3B2E`, used only as a tiny status indicator.
- Avoid gradients and translucent glass panels.

## Type and shape

- System type for settings and accessibility-scaled copy.
- Monospaced system type for camera state, values, and look names.
- Tight 2–3 pt radii; circular shutter is the only strongly rounded primary control.
- Hairline borders and flat fills, with no ornamental shadows.

## Motion

- Short physical feedback only: shutter flash, focus reticle, numeric countdown, press compression.
- No decorative entrance animations.
- Exposure expansion and onboarding page changes use 180–250 ms ease-out state motion.
- Repeated capture actions use only shutter, focus, countdown, and haptic feedback.

## Navigation and feature hierarchy

- Camera is the home surface; there is no generic dashboard.
- The live preview fills the camera surface; flat dark control bands stay pinned to the top and thumb zone.
- Result preview uses a black darkroom viewer so the finished photograph owns the screen; Pocket Roll alone keeps the warm paper/contact-sheet treatment.
- Pocket Roll is a first-level camera action with a live exposure count.
- Default top chrome exposes only flash, shooting mode, Pocket Roll, and one overflow control; timer, camera flip, and settings do not compete with the photograph.
- A7, C1, and N2 each use a distinct miniature body, accent, proof mark, shutter ring, and output character while sharing one interaction grammar.
- Camera selection uses compact physical-object cards, not plain filter tabs.
- Flash modes stay in the capture-mode menu; EV stays collapsed until requested.
- Shooting modes use a descriptive native sheet instead of an unexplained compact menu.
- Pocket Roll keeps Contact Sheet and Pocket Day as persistent bottom actions; backup and roll-management stay secondary.
- Manual exposure and white balance live on a dedicated advanced screen, separate from everyday setup.
- Feature discovery uses sparse, contextual TipKit prompts with strict display limits.
- Creative capture contains group gesture, two-device paired capture, and Dual Memory.
- Imaging Benchmark and Sensor Passport remain Debug-only developer tools.

## Do not

- Do not imitate ProCCD branding or proprietary camera shells pixel-for-pixel.
- Do not use generic glassmorphism, gradients, pill-heavy navigation, or emoji icons.
- Do not label every output as NIGHT or use a generic proof mark that ignores the selected camera.
