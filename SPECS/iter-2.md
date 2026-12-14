# Iteration 2 Spec — Offline-First + Recovery Code

## Goal
Support offline observation creation with queued background sync to Appwrite (`agrilink` database, `observations` collection) and provide a 6-character alphanumeric recovery code (`recovery_codes` collection) so farmers can recover data across reinstalls or session loss.

## Gate Checklist
- [ ] Airplane mode creates 5 observations locally without error
- [ ] Reconnecting syncs pending observations (`synced` -> `true`, `remoteId` stored)
- [ ] 6-character alphanumeric recovery code is shown and can be re-entered to restore `userId`
- [ ] Contract & unit tests pass for recovery code and sync queue
- [ ] `flutter analyze` and `dart format` pass cleanly
