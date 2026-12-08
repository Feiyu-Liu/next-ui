## 0.3.0

- Add `NeoSwitch.loading` for changes that take time. The switch stays
  mounted: the thumb travels to the requested side on its usual spring, a
  spinner fades into the thumb after a short delay, and input is ignored.
  When loading ends the thumb stays if the value arrived and springs back if
  it did not. A loading switch never dims, even when its host also passes a
  null `onChanged` for the duration. Loading started without a request leaves the thumb in place.
  Under reduced motion the spinner is three still dots.

## 0.2.1

- Lighten `NeoSwitch`'s default dark off track so the card thumb no longer
  matches it.

## 0.2.0

- Add `NeoSwitch`, an on/off switch in the neo button family's material: the
  primary surface when on, a recessed muted track when off, and a secondary
  card thumb, all with the theme's smooth corners. The thumb stretches toward
  its destination while pressed, travels on an under-damped spring that
  squashes against the far wall and rebounds, can be dragged or flung, and
  falls back to a short linear slide under reduced motion.
- Add `NeoSwitchSpec` and `NeoButtonThemeData.switchSpec` for its geometry,
  colors, and motion.

## 0.1.0

- Extract SkillDeck's used desktop controls and their dependency closure from
  the pinned source snapshot without changing their behavior.
- Establish an independent MIT package with retained ChunUI MIT notices.
- Keep shaders in the public progressive_blur dependency; include no private assets.
