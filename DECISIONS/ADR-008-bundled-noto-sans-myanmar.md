# ADR-008: Bundled Noto Sans Myanmar font
- Status: Accepted
- Context: Low-end Android devices may lack consistent Burmese glyph rendering or clip line height.
- Decision: Bundle Noto Sans Myanmar in `assets/fonts/` and apply it in `ThemeData.textTheme` with default line-height `1.6`.
