## Color System Decision Protocol (Soft Pastel Utility)

### 1. Autonomous Hue Selection
- Analyze the app's core utility and user mental model, then choose:
  - 1 **Primary Hue (`H`)** (e.g., sage green for calm focus, misty blue for structure, warm oat for daily life).
  - Optional 1 **Analogous Accent Hue** (within 30°–50° of Primary Hue) for secondary highlights or charts.
- Do NOT mix more than 2 chromatic hues outside semantic status colors (success/warning/danger).

### 2. Perceptual Bounds (Use OKLCH)
Generate all design tokens in `oklch(L C H)` within these strict ranges so the aesthetic stays soft, airy, and readable:

- `--bg-canvas` (Page background): `L: 0.97–0.99`, `C: 0.005–0.015`, `H: Primary`
- `--bg-surface` (Cards / Panels): `L: 0.94–0.96`, `C: 0.01–0.025`, `H: Primary`
- `--border-subtle` (Dividers / Inputs): `L: 0.88–0.91`, `C: 0.015–0.03`, `H: Primary`
- `--accent-pastel` (Tags / Selected rows / Badges): `L: 0.87–0.93`, `C: 0.04–0.08`, `H: Primary or Analogous`
- `--accent-solid` (Primary CTA / Active states): `L: 0.48–0.58`, `C: 0.07–0.11`, `H: Primary`
- `--text-primary` (Main copy): `L: 0.22–0.28`, `C: 0.01–0.025`, `H: Primary`
- `--text-muted` (Secondary labels / Hints): `L: 0.48–0.55`, `C: 0.01–0.025`, `H: Primary`

### 3. Utility App Hard Guardrails
- **90 / 8 / 2 Budget**: 90% tinted neutrals, 8% pastel surfaces/badges, 2% solid anchor actions.
- **No Pure Black / Pure White**: Never use `#000000` or `#FFFFFF` for main text or page canvas; always carry a subtle hint of the primary hue.
- **Contrast Gate**: All text on `--bg-canvas`, `--bg-surface`, and `--accent-pastel` must meet WCAG AA (contrast ratio at least 4.5:1). Never put pastel text on a light background.
- **State Derivation**: Generate `hover` and `active` states by shifting Lightness (`L`) by -0.04 / -0.08 rather than inventing new colors.
- **Semantic Status Colors**: Desaturate error/warning/success tones (`C: 0.08–0.12`) so they harmonize with the pastel system instead of looking neon.

### 4. Execution Order
1. First, state your chosen Primary Hue and why it fits this tool.
2. Output the complete CSS custom properties (`:root` tokens).
3. Self-check contrast pairs (`--text-primary` on `--bg-canvas`, white text on `--accent-solid`).
4. Only then write UI components, strictly consuming these tokens.
