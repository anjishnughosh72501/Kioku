# Kioku Diary Overhaul Plan

## Baseline (Phase 0)
- **Branch**: `diary-overhaul`
- **Flutter SDK**: Flutter 3.41.5 • Dart 3.11.3
- **Dependencies**: `flutter pub get` completed successfully.
- **Static Analysis**: `flutter analyze` completed with 0 issues found (ran in 145.4s).
- **Test Suite**: `flutter test` ran 117 tests across all suites, 117 passed (0 failures). Note: existing tests logged expected simulated network / server errors in mock tests (`InviteController`, `UserProfileService`).

## Decisions made
1. **Encryption**: Keep on-device encryption with one vault key; keep the 24-word recovery phrase and app lock.
2. **Where details live**: SQLite database (via `drift`) for entries and albums; media stay as encrypted files with envelope v2.
3. **Optional date**: Date may be empty; entries sort by diary date, then photo (EXIF) date, then date added.
4. **Bulk add**: Multi-select from gallery, select album, import with progress bar, all tagged with `needs_details = 1`.
5. **Existing beta data**: One-time resumable import of local albums; Drive, S3, WebDAV and mesh albums are not imported.
6. **Network & Permissions**: Complete removal of all network layers, permissions, client IDs, and deep links.
7. **Dock navigation**: 5 slots preserved: Home, Albums, Capture, Flashbacks (replacing Friends), Profile.
8. **Decrypted temp video cleanup**: Swept securely on exit and on app boot, matching existing `VideoPlayerScreen` safety guarantees.

9. **Keyset pagination cursor**: `EntryCursor` uses effective date string (`YYYY-MM-DD`), `addedAt` timestamp, and entry `id` for strictly deterministic pagination.
10. **Envelope v2 chunk framing**: 4-byte big-endian uint32 length prefix per SecretStream chunk ensures streaming pull compatibility without memory buffering.

## Implementation Tracking
- [x] **Phase 0**: Baseline recorded (Analysis: 0 issues, Tests: 117/117 passed).
- [x] **Phase 1**: Remove sharing and cloud (backend, friends, cloud providers, social routes & UI, unused deps). Static analysis 0 issues, all 57 tests passed.
- [x] **Phase 2**: Foundations (drift DB, simplified KeyStore, envelope v2 streaming, EntryRepository, beta importer). Analysis: 0 issues, all 61 tests passed.
- [ ] **Phase 3**: Add flows (upload screen overhaul, EXIF capture date, bulk import with progress/resume).
- [ ] **Phase 4**: Read and edit (feed/albums/detail/viewers with new repository, edit details sheet, fill-in pager, "No date" group).
- [ ] **Phase 5**: Flashbacks and copy (Flashbacks in dock, copy rewrites, slim profile screen).
- [ ] **Phase 6**: Platform and docs (remove INTERNET permission, intents, update README/ToS, bump version to 2.0.0+1).
- [ ] **Phase 7**: Backup (if requested).
