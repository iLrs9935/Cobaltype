# Cobaltype UI & Motion Design Specification (`DESIGN_SPEC.md`)

> Architecture & geometry grounded in **https://dinggao.design/** (`4 / 5 / 6 / 8 / 10 pt` crisp continuous rounded rectangles, `1px` hairlines, flat workbench chrome, floating glass HUD capsule strictly over the canvas), paired with an **Editorial Blue & White Magazine Color System** (porcelain whites, glacier mist, midnight sapphire ink, and French editorial cobalt — zero harsh black blocks).

---

## 1. Geometry Discipline

| Element Category | Corner Radius | Height | Rule |
| --- | --- | --- | --- |
| Status tags & format badges (`PNG`, `-96%`, `视觉无损`) | **`4–5 pt`** | `20–22 pt` | Crisp rectangular tag |
| Segmented control active inner tile | **`6 pt`** | `26–32 pt` | Pure `#FFFFFF` inside `8 pt` porcelain tray |
| Segmented control outer tray | **`8 pt`** | `32–38 pt` | `#EDF2F8` porcelain tray + `1px` hairline |
| Buttons, preset tiles, format grid, aspect tiles, inputs | **`8 pt`** | `30 / 34 / 36 / 40 pt` | Clean continuous rounded rect |
| Sidebar active row | **`10 pt`** | `36 pt` | `#EDF3FC` ice-blue tint + `5.5 pt` cobalt dot |
| Empty state / modal card | **`16 pt`** | Auto | `#FFFFFF` + `1px` sapphire hairline + soft shadow |
| Image canvas preview frame | **`14 pt`** | Auto | `#FFFFFF` / checkerboard + `1px` hairline |
| **Floating Canvas HUD Bar ONLY** | **`Capsule`** | `38 pt` | Frosted white glass floating over artwork |

---

## 2. Editorial Blue & White Palette

| Token | Light Mode (Primary) | Dark Mode (Adaptive) | Usage |
| --- | --- | --- | --- |
| `chromeBackground` | `#FFFFFF` | `#101521` | Pure magazine-paper Sidebar & Inspector panels |
| `stageBackground` | `#F4F7FB` | `#0B0F19` | Glacier-mist canvas stage |
| `controlTray` | `#EDF2F8` | `#1A2233` | Porcelain recessed trays, inputs, inactive tiles |
| `controlTrayHover` | `#E2EAF5` | `#232E44` | Gentle azure-tinted hover state |
| `inkPrimary` | `#11223E` | `#F0F4FA` | Deep midnight sapphire ink (never dead harsh black) |
| `inkSecondary` | `#475A78` | `#9FB0CA` | Secondary labels & inactive tabs |
| `inkMuted` | `#7C8DA8` | `#697B98` | Overlines, counts, original sizes |
| `editorialCobalt` | `#1E56C5` | `#3B82F6` | Solid primary CTA (`导出图片`, `选择图片`), active toggles, progress bar, canvas badge |
| `editorialCobaltHover` | `#2A69E0` | `#60A5FA` | Primary CTA hover glow-free elevation |
| `editorialCobaltInk` | `#1748AD` | `#93C5FD` | Selected tile ink text, active slider readouts, focus borders |
| `editorialIceTint` | `#EBF2FE` | `rgba(59,130,246,0.18)` | Luminous ice-blue selected tile fill (`500 KB`, `JPEG`, `16:9`) |
| `editorialIceBorder` | `rgba(30,86,197,0.34)` | `rgba(96,165,250,0.42)` | Crisp hairline around selected ice-blue tiles |
| `hairline` | `rgba(17,34,62,0.08)` | `rgba(219,234,254,0.10)` | `1px` panel & section dividers |
| `hairlineStrong` | `rgba(17,34,62,0.15)` | `rgba(219,234,254,0.18)` | Outlined secondary button border |
| `signalSky` | `#38BDF8` | `#38BDF8` | Target reticle hairline & subtle accent dot |
| `signalGreen` | `#0F8A5F` | `#34D399` | Refined editorial emerald for `100% 无损` & `-XX%` savings |
| `signalGreenTint` | `#ECFDF5` | `rgba(52,211,153,0.14)` | Soft emerald tag fill |
| `signalOrange` | `#D97706` | `#FBBF24` | Unmet tiny-target warning |

---

## 3. Motion Craft

- Tactile press: `scaleEffect(0.98)` with `interpolatingSpring(stiffness: 360, damping: 28)`
- Segmented `6 pt` white tile glide: `matchedGeometryEffect` with `interpolatingSpring(stiffness: 380, damping: 30)`
- Precision fader slider: `#1E56C5` cobalt fill + crisp `#FFFFFF` `5 pt` studio cap with `#2563EB` center hairline reticle
