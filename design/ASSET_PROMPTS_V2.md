# PMA image assets v2: 3D "premium orange" style

These prompts follow the reference boards in `.local/ui_references/pma`
(glossy 3D objects, warm orange gradients, frosted glass, soft studio light).
Paste each prompt into ChatGPT (image generation) or let Codex generate them.
Generated files go to `design/generated/`; the app copies the chosen ones into
`flutter_app/assets/images/3d/` at 512 px (icons) or 1024 px (heroes).

## Shared style (append to every prompt)

> High-end 3D render, soft studio lighting, glossy plastic and frosted glass
> materials, subtle subsurface glow, warm orange palette (#FFA24C, #FF6A3D,
> #E8431F) with charcoal (#2B2A30) and small mint-teal accents (#7CF5D6),
> rounded friendly shapes, clean composition, generous padding, no text, no
> letters, no numbers, no logos, no watermark.

Transparent background unless the prompt says "background".

## Dabba, the mascot (keep this description identical in every Dabba prompt)

> Dabba is a small cardboard-box robot: an orange box body with two lid flaps on
> top like ears, a charcoal rounded face screen with two rounded mint-teal eyes
> and a small smile, a thin antenna with a glowing orange bulb, short charcoal
> arms with round orange hands, two small charcoal feet, faint white circuit
> lines on the right side of the box.

## 1. Heroes (1024 x 1024, transparent)

| File | Prompt |
| --- | --- |
| `login_hero.png` | A glossy chrome-and-orange robotic claw descending from the top edge, gently holding a shiny orange snack pouch; a few small snack chips floating around it; seen slightly from below. |
| `today_hero.png` | A miniature glossy conveyor belt, three small orange snack pouches on it, a frosted-glass thermometer and a humidity droplet standing beside the belt, isometric three-quarter view. |
| `assistant_hero.png` | Dabba (description above) waving one hand, lid flaps slightly open, cheerful, small mint sound-wave arcs near its head, three-quarter view. |
| `hybrid_hero.png` | A glossy smartphone lying at an angle with a glowing orange chip floating just above its screen, and a soft frosted cloud above-right connected to the chip by a thin glowing mint line. |

## 2. Empty states (1024 x 768, transparent)

| File | Prompt |
| --- | --- |
| `empty_entries.png` | Dabba standing next to a short empty glossy conveyor belt holding one snack pouch, looking curious with its head tilted. |
| `empty_alerts.png` | Dabba relaxing, sitting on a stack of two orange boxes, a calm mint-green bell floating above with a small check mark shape. |
| `empty_offline.png` | Dabba holding a small orange umbrella under a soft grey cloud, its other hand holding a phone that still glows warmly. |
| `empty_scan.png` | Dabba holding a paper form up toward a floating glossy phone; a glowing mint scan line crosses the paper. |
| `all_done.png` | Dabba jumping with both arms up, eyes as happy arcs, holding a clipboard with a big mint check mark, small orange sparkles. |

## 3. Section icons (512 x 512, transparent, one object each, same camera angle)

| File | Prompt |
| --- | --- |
| `sec_chips.png` | A glossy puffy orange snack bag with a few golden potato chips spilling out. |
| `sec_peri_peri.png` | A glossy red-orange snack pouch with one small red chili pepper leaning on it. |
| `sec_nimko.png` | A small frosted-glass bowl filled with a mix of crunchy savory snacks (lentils, peanuts, sev). |
| `sec_wafer.png` | Three stacked layered cream wafers, slightly tilted, with a soft shadow. |
| `sec_chocolate.png` | A glossy chocolate bar partly unwrapped from an orange wrapper, two squares broken off. |

## 4. Feature tiles (512 x 512, transparent)

| File | Prompt |
| --- | --- |
| `tile_insights.png` | A floating frosted-glass panel with glossy orange 3D bar and area charts rising out of it. |
| `tile_automations.png` | A glossy orange bell interlocked with a charcoal gear, a small mint clock hand on the gear. |
| `tile_scan.png` | A sheet of paper with a curled corner turning into a neat glossy table of rows as it passes through a glowing mint frame. |
| `tile_voice.png` | A glossy orange microphone with mint sound-wave rings around it. |

## 5. Submission art (background allowed)

| File | Size | Prompt |
| --- | --- | --- |
| `devpost_thumbnail.png` | 1536 x 1024 | Background: smooth warm orange gradient (#FFA24C to #E8431F). Center-left: a premium phone mockup tilted slightly showing an abstract orange dashboard UI (cards and charts, no readable text). Right: Dabba waving. Floating around: a snack pouch, a thermometer, a glowing chip. Lots of clean space at the top. |
| `video_title.png` | 1536 x 864 | Background: warm off-white (#F6F3F1) with a large soft orange gradient circle behind the subject. Dabba holding a phone that shows a glowing chip icon, two snack pouches and a frosted thermometer beside it. Leave the left third empty for a title added later. |

## Tips for ChatGPT

- Ask for one image per message; say "transparent background PNG" again.
- If Dabba drifts between images, upload `assistant_hero.png` and say
  "same character, same materials, new pose: ...".
- Keep the camera angle the same for the five section icons ("three-quarter
  view from slightly above, same lighting as before").
