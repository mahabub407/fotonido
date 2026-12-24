# Testing

## Automatic tests (run on every push by GitHub)

| What | Where | Checks |
|---|---|---|
| Computer app, 27 tests | `computer/internal/app/*_test.go` | resume after a dropped connection and after a restart, damaged files refused, never more data than the file size, duplicates skipped (also across phones), edited photos backed up again, half-written index line after a power cut, re-check from disk before freeing space, full disk refused, unsafe file names cleaned (`../`, `CON`, `:*?`), 20 uploads at once, wrong certificate refused, pairing rules, browser page can be turned off, only home-network addresses answered, status page protected from other web sites, every language has every sentence with the same blanks ({n}, {computer} …) as English |
| Phone page, 14 checks | `e2e/e2e.mjs` | the real computer app with a phone-sized browser slowed to a cheap phone's speed: the QR code on the computer page is read, the page opens in under 3 s, 12 photos and a 25 MB video arrive byte for byte, choosing them again sends nothing, the computer is shut off in the middle of a 100 MB video and the copy finishes undamaged after it restarts, the language setting switches the page (all 33 languages listed) and Arabic flips it right to left, a removed phone is told to scan again |
| Phone app, 9 tests | `phone-app/test/engine_test.dart` | the app's real backup code against the real computer app: every photo byte for byte and only once, nothing sent twice after reinstalling, edited photo sent again, carries on after the computer stops mid-video (resumes, doesn't restart), free up space removes only photos the computer re-checked (not recent ones, not ones missing on the computer, not ones edited on the phone), wrong certificate refused, removed phone told, computer found again after its address changes |
| App screens, 19 checks | `phone-app/test/screens_test.dart` | every screen drawn at 360 × 740 in English, Spanish and Arabic (right to left), plus settings and the language list, and a check that the app and the computer carry the same translations; pictures in `phone-app/test/screens/` |

## On real phones

These can't be tested without real devices. Please try them and note what happens.

**Android app**

- [ ] Install the APK, scan the code, connect, allow all photos. The first backup starts.
- [ ] A photo taken now appears on the computer within about an hour while charging on Wi-Fi,
      with the app closed.
- [ ] Turn Wi-Fi off in the middle of a big video, then back on. It finishes on the next run.
- [ ] The backed-up photos open on the computer and still show where they were taken.
- [ ] Free up space: the phone asks first, the photos go to the trash, and they are on the computer.
- [ ] On an older or cheaper phone (2 to 3 GB of memory), the app stays smooth with thousands of photos.
- [ ] Android 14 and newer: choose "Allow limited access" and check that only those photos are sent.

**Languages**

- [ ] A native speaker reads each language they know (Settings → Language) and fixes anything
      that sounds wrong. Every language other than English was machine-translated.
- [ ] Arabic, Persian and Urdu read right to left on a real phone.
- [ ] A phone set to another language opens the app in that language.

**Phone page (no app), on iPhone and Android**

- [ ] Scanning the code opens the page and connects.
- [ ] Choosing 100+ photos works, and the page can be left on screen until it finishes.
- [ ] Choosing the same photos again sends nothing.
- [ ] On iPhone: whether photos arrive as HEIC or JPEG, and whether location is kept.

**iPhone app** (needs a Mac with Xcode)

- [ ] `flutter build ios`, install on an iPhone, scan, connect, allow full access.
- [ ] iPhone asks about "devices on your local network": allow it, and the backup runs.
- [ ] Whether the background backup ever runs overnight while charging.

**Computer**

- [ ] Windows 10 and 11: the firewall question appears, and phones connect after **Allow**.
- [ ] Mac: **Open Anyway** works, and "Start with this computer" survives a restart.
- [ ] Change the folder to an external drive, back up, unplug the drive: backups stop with a clear message.
