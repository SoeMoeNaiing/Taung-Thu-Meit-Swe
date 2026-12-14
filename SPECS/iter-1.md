# Iteration 1 Spec — No-Login Persistence

## Goal
Save and view field observations locally in `drift` (SQLite) scoped to the anonymous user ID, with bilingual UI (`my` / `en`) and zero hardcoded strings.

## Gate Checklist
- [ ] Write observation → kill app → reopen → observation persists
- [ ] Device B (`userId` B) cannot see Device A's (`userId` A) observations
- [ ] All visible strings live in `app_en.arb` + `app_my.arb`
- [ ] Unit test passes for `ObservationRepository` contract
- [ ] `flutter analyze` and `dart format` pass cleanly
