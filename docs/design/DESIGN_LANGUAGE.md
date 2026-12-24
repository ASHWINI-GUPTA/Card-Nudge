# Card Nudge design language

Version 1.0 · based on **Material Design 3** · light and dark

This is the reference for how Card Nudge looks and behaves. Use it when you add or change any screen.
The living version is [`docs/redesign/design-language.html`](../redesign/design-language.html) (swatches, type, components, icons).
The screens are in [`docs/redesign/index.html`](../redesign/index.html).

| File | What it is |
|---|---|
| `docs/design/DESIGN_LANGUAGE.md` | This document |
| `docs/design/tokens.json` | All tokens, machine readable (colour, type, shape, spacing, motion) |
| `docs/design/flutter/app_theme.dart` | Ready-to-use `ThemeData` for light and dark, plus `StatusColors`, `AppSpace`, `AppRadius`, `AppMotion` |
| `docs/redesign/tokens.css` | The same colour tokens as CSS variables, used by the HTML mockups |
| `docs/redesign/design-language.html` | Visual style guide |
| `docs/redesign/index.html` | Clickable mockups of every screen |

---

## 1. Principles

1. **Answer "what do I owe, and when?" first.** The most important number is the biggest thing on screen.
2. **Calm, not alarming.** Colour is for meaning. Most of the app is quiet surfaces; only overdue and due-soon speak up.
3. **The card is the hero.** Credit cards are what people recognise, so they look like their bank, with real bank and network logos.
4. **Nudge, don't nag.** Gentle reminders in plain words ("Pay today, skip the late fee"), never shame.
5. **Standard Material.** Use stock Material 3 widgets, themed once. Fewer custom parts means less to maintain and a familiar feel on Android.
6. **Light and dark are equals.** Everything is designed in both from the start.

## 2. Brand

The palette comes from the launcher icon (`assets/icons/icon.png`): a **blue card** with an **orange bell**.

| | Hex | Becomes |
|---|---|---|
| Brand blue | `#005CF4` | Seed of the scheme, `primary` |
| Bell orange | `#F94010` | `tertiary`, the "nudge" colour |
| Chip gold | `#F3B624` | The chip on card faces |

- Use the icon as is. Do not recolour, outline or crop it. It appears on the sign-in screen, in About and on the mockups.
- **Orange is a highlight, not a status.** Never use `tertiary` for overdue or errors; that is `error`.

## 3. Colour

Colours are **Material 3 roles**. In code always write `Theme.of(context).colorScheme.primary` (or `context.colors.primary`), never a hex or `Colors.xxx`.

The scheme was generated from the icon blue with Material's tonal palettes: primary chroma 88 (vivid, matches the icon), secondary 16, neutral 4, neutral-variant 8, tertiary from the bell hue. Contrast follows the standard M3 tone pairs, so every `on*` colour meets WCAG AA against its container.

### Core roles
| Role | Light | Dark | Use |
|---|---|---|---|
| `primary` | `#0052dc` | `#b4c5ff` | Filled buttons, today marker, progress, links |
| `onPrimary` | `#ffffff` | `#002a78` | Text/icons on primary |
| `primaryContainer` | `#dbe1ff` | `#003da9` | FAB, banners, avatar, callouts |
| `onPrimaryContainer` | `#00174b` | `#dbe1ff` | Text/icons on primaryContainer |
| `secondary` | `#595e72` | `#c1c5dd` | Rarely used directly |
| `secondaryContainer` | `#dde1f9` | `#414659` | Selected nav indicator, selected chips/segments, tonal buttons |
| `onSecondaryContainer` | `#161b2c` | `#dde1f9` | Content on secondaryContainer |
| `tertiary` | `#a9371b` | `#ffb4a3` | The nudge: bell, "found in SMS" actions |
| `tertiaryContainer` | `#ffdad2` | `#881f05` | Nudge cards and highlights |
| `onTertiaryContainer` | `#3d0700` | `#ffdad2` | Content on tertiaryContainer |
| `error` | `#ba1a1a` | `#ffb4ab` | Overdue, over-limit, destructive |
| `errorContainer` | `#ffdad6` | `#93000a` | Overdue pill and card |
| `onErrorContainer` | `#410002` | `#ffdad6` | Content on errorContainer |

### Surfaces and text
| Role | Light | Dark | Use |
|---|---|---|---|
| `surface` | `#fbf8fd` | `#131316` | Screen background |
| `surfaceContainerLow` | `#f5f3f7` | `#1b1b1f` | Bottom sheets |
| `surfaceContainer` | `#efedf1` | `#1f1f23` | Cards, list rows, navigation bar |
| `surfaceContainerHigh` | `#e9e7ec` | `#292a2d` | Nested elements inside cards, dialogs |
| `surfaceContainerHighest` | `#e4e2e6` | `#343438` | Tracks, bars, empty states |
| `onSurface` | `#1b1b1f` | `#e4e2e6` | Primary text and icons |
| `onSurfaceVariant` | `#45464f` | `#c5c6d0` | Secondary text, captions |
| `outline` | `#757680` | `#8f909a` | Field borders, segmented borders, chip borders |
| `outlineVariant` | `#c5c6d0` | `#45464f` | Dividers, hairlines |
| `inverseSurface` | `#303034` | `#e4e2e6` | Snackbar background |
| `inverseOnSurface` | `#f2f0f4` | `#303034` | Snackbar text |
| `inversePrimary` | `#b4c5ff` | `#0052dc` | Snackbar action |

### Status colours (extension)
Material 3 has no success or warning role, so the app adds them as a theme extension (`StatusColors`, read with `context.status.success`).
| Role | Light | Dark | Use |
|---|---|---|---|
| `success` | `#006d3a` | `#69dd92` | Paid, healthy utilization (under 30%) |
| `successContainer` | `#86faac` | `#00522a` | On-time pill, paid tick |
| `onSuccessContainer` | `#00210e` | `#86faac` | Content on successContainer |
| `warning` | `#835400` | `#ffb957` | Due soon, utilization 30-70% |
| `warningContainer` | `#ffddb5` | `#643f00` | Due-soon pill and card |
| `onWarningContainer` | `#2a1800` | `#ffddb5` | Content on warningContainer |

### What colour means

| Meaning | Role | Examples |
|---|---|---|
| Overdue, over limit, destructive | `error` family | "Overdue 2d" pill, utilization above 70%, Delete |
| Due soon, watch | `warning` family | Due within 7 days, utilization 30-70% |
| Paid, healthy | `success` family | "On time", utilization under 30% |
| Nudge | `tertiary` family | "Found in SMS", reminder highlights |
| Main action | `primary` | One filled button per view |
| Selected | `secondaryContainer` | Nav indicator, chips, segments |

Always pair colour with a word or icon ("Overdue 2d"), never colour alone.

### Card face colours (the only unthemed colours)
A credit card looks like its bank in both light and dark.
- Gradient 135°, from the card's colour to the same colour mixed 75% with black. The card's colour comes from `lib/constants/popular_cards.dart` when the bank and name match a known card, otherwise `BankModel.colorHex`.
- Matte black cards (Amazon Pay, Infinia, Diners Black, Magnus) are solid, without the gradient.
- **Chip:** 42 × 32, radius 6, with EMV contact pads. Gold by default, silver on the matte black cards.
- **Contactless:** four open waves beside the chip, never an icon in a circle.
- **Fine lines:** 1dp rings every 7dp, 5% white, centred at 85% across and 120% down, on every face.
- **Decoration:** one faint origami figure, upper right, facets 3-9% white: crane, boat, plane, butterfly, fox or fish. It is picked from the card name and last four digits, so it looks random but never changes for that card. No large ring or circle shapes.
- **Layout:** bank logo and name top left, status pill top right, chip mid-card, masked number bottom left, network bottom right, billing strip below.
- Faces are at most 420dp wide; wider screens centre them.
- Colours are approximations of real cards. Do not copy bank or co-brand artwork.
- Per-bank values are in `tokens.json` under `cardFace.banks`.
- Text on the card face is always white.

### Chart colours
`#4C8DFF #FF4D8D #38BDF8 #FF8A3D #FF5C50 #A78BFA #34D399 #FBBF24`. A card keeps the same chart colour everywhere (due-share bar, date ribbon, donut), including when a filter hides other cards. In legends and lists, identify the card with its **bank logo** (`CardBankLogo`) beside the chart colour, not a drawn thumbnail.

## 4. Typography

**Roboto** (Flutter default) with the standard Material 3 scale. Only weights 400 and 500.

| Style | Size / line | Weight | Use |
|---|---|---|---|
| displayMedium | 45 / 52 | 400 | Hero amount ("You owe") |
| displaySmall | 36 / 44 | 400 | Sign-in headline |
| headlineMedium | 28 / 36 | 400 | Screen titles |
| titleLarge | 22 / 28 | 400 | Section titles |
| titleMedium | 16 / 24 | 500 | List titles, amounts |
| titleSmall | 14 / 20 | 500 | Group headers |
| bodyLarge | 16 / 24 | 400 | Paragraphs, input text |
| bodyMedium | 14 / 20 | 400 | Secondary text |
| bodySmall | 12 / 16 | 400 | Captions, row subtitles |
| labelLarge | 14 / 20 | 500 | Buttons |
| labelMedium | 12 / 16 | 500 | Nav labels, pills |
| labelSmall | 11 / 16 | 500 | Card meta |

- Sentence case everywhere. No all-caps labels.
- Money is `₹` + Indian digit grouping (`₹2,31,110`). Use `FormatHelper`.
- Respect system font scale up to the existing cap in `credit_card_app.dart`.

## 5. Shape

| Token | dp | Used for |
|---|---|---|
| xs | 4 | Snackbar |
| sm | 8 | Chips, status pills |
| md | 12 | Text fields, small tiles |
| lg | 16 | Cards, list rows, FAB |
| xl | 28 | Bottom sheets, dialogs |
| full | 999 | Buttons, navigation indicator, segmented button |
| cardFace | 20 | Credit card face |

## 6. Elevation and surfaces

Depth is **tonal**, not shadow.

| Level | Role | Use |
|---|---|---|
| 0 | `surface` | Screen |
| 1 | `surfaceContainerLow` | Bottom sheets |
| 2 | `surfaceContainer` | Cards, rows, navigation bar |
| 3 | `surfaceContainerHigh` | Dialogs, nested elements inside a card |
| 4 | `surfaceContainerHighest` | Progress tracks, empty areas |

Shadows only on the FAB and the credit-card face. Set `surfaceTintColor: Colors.transparent` on cards and sheets (done in `AppTheme`).

## 7. Spacing and layout

- 4dp grid: 4, 8, 12, 16, 20, 24, 32, 40, 48.
- Screen margin **16**, card padding **16**, gap between cards **12**, between sections **24**.
- Touch targets at least 48 × 48.
- Bottom padding for scroll content: 96 (navigation bar 80 + breathing room); FAB sits 16 above the bar.
- Tablets and landscape: cap content width at 600dp and centre it.

## 8. Iconography

Material Icons, 24dp. Navigation: outlined when inactive, filled when active.

| Where | Icon (active / inactive) |
|---|---|
| Dashboard tab | `Icons.dashboard` / `dashboard_outlined` |
| Cards tab | `Icons.credit_card` / `credit_card_outlined` |
| Dues tab | `Icons.event_note` / `event_note_outlined` |
| Settings tab | `Icons.settings` / `settings_outlined` |
| Add | `Icons.add` |
| Alerts | `Icons.notifications_outlined` |
| Bill from SMS | `Icons.sms_outlined` |
| Paid | `Icons.check` |
| Edit / Delete / Archive | `edit_outlined` / `delete_outline` / `archive_outlined` |
| Privacy / on-device | `verified_user_outlined`, `lock_outline` |
| High usage | `warning_amber_rounded` |
| EMI / Spend | `calculate_outlined` / `bar_chart` |
| Paste message | `content_paste` |

Brand imagery: `assets/icons/icon.png` (app), `assets/bank_icons/*.svg` (21 banks), `assets/card_networks_icons/*.svg` (Visa, Mastercard, RuPay, Amex, Diners, Discover).

## 9. Components

| Component | Flutter | Spec |
|---|---|---|
| Navigation bar | `NavigationBar` | 80dp, `surfaceContainer`, indicator `secondaryContainer`, unpaid count `Badge` on Dues |
| FAB | `FloatingActionButton` | 56dp, `primaryContainer`, radius 16. Opens the Add sheet (new card, log payment, paste message) |
| Top app bar | `AppBar` / `SliverAppBar.large` | `surface` background, `onSurface` text. **No blue bar with white text** |
| Card | `Card` | `surfaceContainer`, radius 16, no elevation, no border |
| Buttons | `FilledButton`, `FilledButton.tonal`, `OutlinedButton`, `TextButton` | 40dp, full radius. One filled button per view |
| Segmented button | `SegmentedButton` | Upcoming / Paid, network, year, payment amount |
| Filter chip | `FilterChip` | Radius 8, 32dp, check mark when selected |
| Status pill | `Container` + `labelMedium` | 24dp, radius 8, container colours of error / warning / success / tertiary |
| Text field | `TextField` (outlined) | Radius 12, label floats, focused border `primary` 2dp |
| Switch | `Switch` | Default M3 |
| Slider | `Slider` | Default M3 (EMI calculator) |
| Bottom sheet | `showModalBottomSheet` | Radius 28, drag handle, `surfaceContainerLow` |
| Dialog | `AlertDialog` | Radius 28, only for destructive confirmation |
| Snackbar | `SnackBar` (floating) | `inverseSurface`; add **Undo** where the action is reversible |
| Progress ring | `CircularProgressIndicator(value:)` or custom | Utilization, due countdown, EMI split |

## 10. Screen patterns

- **Dashboard** (informative). Greeting row; hero "You owe" amount with a share bar split by card; wallet fan; "Needs a nudge" horizontal cards (overdue, bills found in SMS, high usage); a three-week date ribbon with the amount on each due date; health bento (utilization gauge, available credit, spend change); four-month bars; tools.
- **Cards (wallet).** A snapping carousel (`PageView`, viewport fraction about 0.8) of full cards. Below, the details of the centred card: next payment with *Log payment*, utilization ring, available credit, billing cycle bar. Filters as chips above.
- **Dues.** Two tabs as a segmented button: *Upcoming* (grouped Overdue / This week / Later, each with a total) and *Paid* (summary, then months, **labelled with their year**, with date, method and On time / late tag). Bills found in messages appear as a banner above Upcoming.
- **Spend analysis.** Year chips; a summary card like the Paid summary (total, change vs last year, monthly average, active months, cards); four insight tiles; monthly trend (bar or line); spend by card (donut and list with bank logos); card by card. Sections are `surfaceContainer`, no borders.
- **Card details.** Card, next payment, billing-cycle timeline, limit and utilization, perks, history.
- **Add / edit card.** One form, two modes. Numbered steps: 1 Bank and card, 2 Billing cycle, 3 Preferences. Bank is a searchable sheet (popular grid, A-Z list, add-your-own). Billing uses steppers and states the result ("Bill on the 4th, pay by the 24th"). Live card preview on top. The card name field suggests popular cards and fills the network.
- **Bill inbox.** Original message with the matched amount, card and date highlighted, a match score, and Add / Edit / Skip.
- **Sign-in.** App icon, one due ring as the hero, short headline, Google as the main action, demo as a text button.
- **Empty and celebration states.** One illustration (`AppGraphicWidget`), one sentence, one action.

## 11. Motion

| Token | Curve | Duration | Use |
|---|---|---|---|
| standard | `Cubic(0.2, 0, 0, 1)` | 200ms | Chips, switches, colour changes |
| emphasizedDecelerate | `Cubic(0.05, 0.7, 0.1, 1)` | 350-500ms | Sheets, carousel snap, ring sweep on first paint |
| emphasizedAccelerate | `Cubic(0.3, 0, 0.8, 0.15)` | 200ms | Dismissals |

Honour `MediaQuery.disableAnimations`.

## 12. States and accessibility

- State layers: hover 8%, focus 10%, pressed 10%, dragged 16%. Disabled content 38%, disabled container 12%.
- Contrast: text 4.5:1, large text and icons 3:1. Use the role pairs (`primary` / `onPrimary`) and you get this for free.
- Every icon-only button has a tooltip / semantics label.
- Status is never colour only.
- Test at 200% font scale and in dark theme.

## 13. Voice

- Plain and friendly: "Pay today, skip the late fee."
- Say what happened and what to do: "HSBC Platinum is overdue by 2 days. Log payment."
- Numbers over adjectives: "Pay ₹57,110 to get under 30%."
- No exclamation marks except celebration ("All caught up").

## 14. Adopting this in the Flutter app

1. Copy `docs/design/flutter/app_theme.dart` to `lib/presentation/theme/app_theme.dart`.
2. In `lib/credit_card_app.dart` replace the two `ThemeData(colorSchemeSeed: Colors.blue, ...)` with `AppTheme.light()` and `AppTheme.dark()`.
3. Replace hard-coded colours with roles. Known places to change:
   - `dashboard_screen.dart`: `Color(0xFF43A047)` → `context.status.success`, `Color(0xFFFF8F00)` / `0xFFFFB300` → `context.status.warning`, `Color(0xFF00897B)`, `0xFF7E57C2`, `0xFFE65100` quick-action colours → `primary` / `secondary` / `tertiary` containers.
   - `cards_screen.dart`, `due_screen.dart`, `archived_cards_screen.dart`: `backgroundColor: theme.primaryColor` + white titles → default `AppBar`.
   - `home_screen.dart`: keep `NavigationBar`; drop the explicit `backgroundColor`/`elevation` (theme provides them).
4. Make the dashboard hero a `Card` in `primaryContainer` (or the bank gradient for a single card), and swap the stacked list in Cards for the carousel.
5. Add `FilledButton`, `SegmentedButton`, `FilterChip` where the app uses custom containers today.
6. Use `assets/icons/icon.png` on `auth_screen.dart` (already does) and in the about tile.
7. Verify both themes on a small phone and at large font scale.

Suggested order: theme and colours (low risk) → navigation and app bars → dashboard → cards carousel → dues tabs → add/edit card → sign-in.

## 15. Changing the design

- Change `tokens.json` first, then `tokens.css` and `app_theme.dart`. To regenerate colours, pick a new seed and rebuild the tonal palettes (material-color-utilities).
- If you need a colour that is not here, add a role to `StatusColors` rather than a one-off `Color(...)`.
- Update this document and the visual guide in the same change.
