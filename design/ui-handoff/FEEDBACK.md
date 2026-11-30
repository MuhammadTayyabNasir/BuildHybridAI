# UI/UX review: feedback and actions

Review of the v1.0.1 screenshots and the Android app by our UI/UX developer
(30 Nov 2026), and what was done about it. Design is subjective, so the open
points below need the client's call.

## Reviewer's comments

> Some screens look a bit cluttered, and the layout could be better. For the
> navigation bar (mobile), in the rest state only icons should be displayed;
> when you press an icon you should see the text below it. It would look more
> neat. The rest looks okay. You can ask the client for his feedback, because
> design is subjective after all.

## Done

| # | Item | Change |
|---|---|---|
| 1 | Mobile nav bar | Rest state shows icons only. The selected tab shows its icon with the label underneath, in a soft ember highlight; the label animates in. Long-press shows a tooltip, and screen readers still read every label. (`lib/ui/pma_ui.dart`, `PillNavBar`) |
| 2 | Paper forms screen | New "Optimised for one form" card: names the supported sheet (Daily process monitoring packing report, Doc 4U-D01), shows a miniature of its column headings, and warns that other layouts need careful review. |
| 3 | Paper forms accuracy | Stacked first-weight cells ("21/20") and stray tick marks no longer block saving. The first number is kept and the cell is highlighted for the reviewer. |

## Open: needs the client's feedback

"Some screens look cluttered" doesn't say which screens. Candidates found in
the hand-off screenshots, with the change we'd suggest:

| # | Screen | What may feel cluttered | Suggested change | Client decision |
|---|---|---|---|---|
| A | Today (phone) | Hero, still-to-record, automations, paper forms and sections all on one long page | Collapse "Automations" and "Scan paper forms" into one "Tools" row of two small tiles | ☐ yes ☐ no |
| B | Assistant | Status line, Live, language switch and example chips compete at the top | Move Live and the language switch into one overflow menu; show example chips only until the first message | ☐ yes ☐ no |
| C | Section page (header) | Several header icons plus a menu | Keep two icons, move the rest into the menu | ☐ yes ☐ no |
| D | Review grid (paper forms) | Long validation text pushes data off-screen | Show a short red badge per row; full text on tap | ☐ yes ☐ no |
| E | Settings | Long single list | Group into cards: Account, Shifts & limits, AI, Data | ☐ yes ☐ no |
| F | Insights | Weekly presentation card and dashboard area | Keep as is unless the client sees a problem | ☐ yes ☐ no |

Questions for the client:
1. Which screens felt cluttered to you? Please mark A–F, or name others.
2. Is the new icon-only nav bar clear enough for floor operators, or should
   labels stay visible on every tab?
3. Any colours, fonts or illustrations you'd like changed?

Screenshots for reference: [`android/`](android/), [`web-phone/`](web-phone/),
[`web-desktop/`](web-desktop/).
