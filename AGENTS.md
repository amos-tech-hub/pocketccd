# PocketCCD (Aurel) Workspace Rules

## Product North Star & Decision Gate
Before proposing, designing, or modifying **anything** — including **UI, features, imaging/film quality, App Store screenshots, creatives, App Icon/logo, copywriting, and pricing/paywall** — ALWAYS evaluate against two non-negotiable standards first:
1. **US App Store Photography #1 Standard:** Is this genuinely top-1 caliber compared against the best photography apps in the US market (e.g., Halide, Mood.camera, Dazz Cam, Kino), not merely "good enough"? Be brutally honest and objective — never flatter or sugarcoat weaknesses.
2. **Emotional Value, Perceived Worth & Tactile Experience (情绪价值与体验):** Does it deliver immediate emotional resonance, desire to share (Instagram / Xiaohongshu / X), and perceived craftsmanship that justifies paying? Technical correctness alone is never enough if it feels clinical or forgettable.
3. **Flagship 35mm Film & Cinema Identity (Abandon Old CCD Mindset):** Aurel is a flagship **35mm film, cinema & timeless photography camera**, NOT a cheap retro CCD gimmick app. Never let old "Pocket CCD" framing dominate user-facing brand positioning, headlines, camera ordering, or UI copy. Keep retro digicam/CCD bodies as a secondary heritage category and harvest `ccd`/`digicam` search traffic quietly in backend ASO keywords only.

## Testing & Verification Workflow
- After routine code edits, run **only** a fast build check (`xcodebuild build`) or the minimal targeted test suite directly related to the change (using `-only-testing:PocketCCDTests/<SuiteName>`).
- **Do NOT** automatically run the full regression test suite (all 149+ tests / full staged sample render matrix) after every edit.
- Run the full test suite **only** when the user explicitly asks to run tests (e.g., "测试", "跑全量测试").
- **Do NOT** run `xcodebuild archive`, `xcodebuild -exportArchive`, or upload builds to App Store Connect unless the user explicitly instructs you to archive/upload in that exact turn.
