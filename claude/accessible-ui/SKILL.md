---
name: accessible-ui
description: "Make UI work readable for people with color blindness or low vision. Use whenever you create, restyle or review anything people look at: a web UI, dashboard, chart, color theme, status color or badge, HTML report or generated image, in public and private projects alike. Load it BEFORE choosing colors or writing the markup."
---

# accessible-ui

About 1 in 12 men have color blindness, most often red-green. A status shown
only as green or red can be invisible to them. The fix is cheap at the start of
a UI and expensive at the end, so apply this to every UI, not only public ones.

**Color is never the only signal.** Every color that carries meaning has a
second cue beside it: an icon, a label or a shape. This comes before choosing a
better palette, because users can load their own theme and replace yours.

## Where colors come from

[theme-guide](https://github.com/dvystrcil/theme-guide) owns the color roles
and their values. Use its roles. Do not copy color values into this skill or
invent new status colors in an app. If a role looks wrong, fix it there.

## Checklist

1. **Status:** success, warning, error and info each have an icon with its own
   shape, or a text label. Four dots of the same shape do not count.
2. **Forms:** an invalid field shows an error message in text, not only a red
   border. A required field says so.
3. **Links in body text:** underlined, or otherwise distinct without color.
4. **Charts:** label lines and bars directly where they fit. Otherwise vary the
   line style or marker shape as well as the color.
5. **Text contrast:** at least 4.5:1 against its background, or 3:1 for large
   text (24 px, or bold from about 18.7 px).
6. **Everything else that matters:** controls, focus rings, icons and chart
   marks reach at least 3:1 against what they sit next to.
7. **Light and dark:** check both. A color that passes on dark often fails on
   light.

## Check it before the PR

1. Open the UI in Chrome. In DevTools, open **Rendering** and find
   **Emulate vision deficiencies**.
2. Choose achromatopsia (grayscale). Every status, link and chart series must
   still be readable.
3. Repeat with protanopia, deuteranopia and tritanopia.
4. Attach the grayscale screenshot to the PR.

If the app has a test suite, add a test for the contrast ratios of its fixed
colors. Compute the ratio; do not judge it by eye.

A simulation finds problems. It does not prove that real users are fine, so do
not claim more than "checked in simulation".

## Limits

- **Existing apps:** fix the part you are already changing. File an issue for
  the rest instead of growing the PR.
- **Other people's projects:** follow their style guide. Raise a problem as a
  suggestion, not as a surprise change.
- **Imported themes:** warn about colors that are hard to tell apart. Never
  change the user's colors silently.
- **Which standard:** WCAG 2.2. The WCAG 3 draft of September 2026 had not
  chosen its contrast algorithm, so do not design to it, or to APCA, instead.

## Sources

- [WCAG 2.2: Use of Color (1.4.1)](https://www.w3.org/WAI/WCAG22/Understanding/use-of-color.html)
- [WCAG 2.2: Contrast (1.4.3)](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)
- [WCAG 2.2: Non-text Contrast (1.4.11)](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)
- [National Eye Institute: Color Blindness](https://www.nei.nih.gov/eye-health-information/eye-conditions-and-diseases/color-blindness)
