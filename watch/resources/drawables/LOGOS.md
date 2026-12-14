# Provider logos

The bitmaps here (28x28 for the glance, 48x48 for the full view) are downscaled copies of each provider's own official icon. They are trademarks of their owners and are used only to label which provider a number belongs to, in a personal app that is sideloaded and not published on the Connect IQ Store. Check the owners' brand terms again before publishing anything that uses them.

| File | Source (official) | Owner |
|---|---|---|
| `logo_claude.png`, `logo_claude_48.png` | `https://claude.com/icon.png` (Claude site icon, 192x192; vector at `https://claude.com/icon.svg`) | Anthropic. Brand terms: https://www.anthropic.com/legal/trademark-guidelines |
| `logo_gemini.png`, `logo_gemini_48.png` | `https://www.gstatic.com/lamda/images/gemini_sparkle_4g_512_lt_f94943af3be039176192d.png` (icon served by gemini.google.com, 512x512) | Google. Brand terms: https://about.google/brand-resource-center/ |

Antigravity has no separate icon here: its quota windows are Gemini quota, so the Gemini mark is used.

Processing: crop transparent margin, pad to square, resize to 28x28 and 48x48 with Lanczos, keep RGBA (FR165 is 16-bit colour with alpha blending, per the SDK's `fr165/compiler.json`).
