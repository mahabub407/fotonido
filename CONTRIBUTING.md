# Contributing to Fotonido

Thank you for helping. Fotonido is small on purpose: a computer app in Go, a phone page in plain
JavaScript, and a phone app in Flutter. You can usually change one part without touching the
others.

New here? Look at issues labelled
[`good first issue`](../../issues?q=is%3Aopen+label%3A%22good+first+issue%22). Each one says
where the code is and how to check your change. Issues labelled
[`help wanted`](../../issues?q=is%3Aopen+label%3A%22help+wanted%22) are bigger.
[`translation`](../../issues?q=is%3Aopen+label%3Atranslation) issues need no programming at all.

Before you start on something, leave a comment on the issue so two people don't do the same work.
For anything not in an issue yet, open one first and say what you'd like to change.

## Where things are

| Part | Folder | Built with |
|---|---|---|
| Computer app (receives photos, QR code, status page) | `computer/` | Go, standard library only plus `golang.org/x/sys` and `rsc.io/qr` |
| Phone page (no install, served by the computer app) | `computer/internal/app/web/phone/` | Plain HTML, CSS and JavaScript |
| Computer status page | `computer/internal/app/web/admin/` | Plain HTML, CSS and JavaScript |
| Translations (shared by all three) | `computer/internal/app/web/i18n/` | JSON files, one per language |
| Phone app | `phone-app/` | Flutter 3.50 |
| Website source | `website/` and `docs/legal/` | Plain HTML and Markdown, built into `site/` by `tools/build_site.py` |
| Automated browser test | `e2e/` | Node 22 and Playwright |

How the phone and the computer talk is described in the README under
[How the phone and computer talk](README.md#how-the-phone-and-computer-talk).

## Set up and run

You only need the tools for the part you change.

**Computer app (Go 1.26 or newer):**

```bash
cd computer
go run . --config /tmp/fotonido-dev --backup-dir /tmp/fotonido-photos
```

This opens the status page with a QR code. Using `--config` and `--backup-dir` keeps your test
settings and photos apart from a real install. A phone on the same Wi-Fi can scan the code.

```bash
cd computer
go vet ./...
go test -race -count=1 ./...
```

**Phone page:** edit the files in `computer/internal/app/web/phone/` and run the computer app
again; the page is built into the program. To run the browser test:

```bash
(cd computer && go build -o ../dist/fotonido-test .)
python3 -m pip install pillow             # and ffmpeg from your system's package manager
python3 e2e/make_media.py /tmp/kmp-e2e
cd e2e && npm ci && npx playwright install chromium && node e2e.mjs
```

**Phone app (Flutter 3.50):** the app's tests start the real computer app, so build it first.

```bash
(cd computer && go build -o ../dist/fotonido-test .)
cd phone-app
flutter pub get
flutter analyze
flutter test
flutter run            # on a connected Android phone or emulator
```

If your change moves anything on a screen, `flutter test --update-goldens test/screens_test.dart`
redraws the pictures in `phone-app/test/screens/`. Include them in your pull request.

**Translations:** edit `computer/internal/app/web/i18n/<code>.json`, then run
`tools/sync_i18n.sh` to copy them into the phone app, and `cd computer && go test ./...` to check
that every sentence is still there with the same `{placeholders}` as English.

**Website:** edit `website/` or `docs/legal/`, then run `python3 tools/build_site.py` and commit
both the source and the rebuilt `site/`.

## Pull requests

- Keep one change per pull request. Small ones get reviewed faster.
- Run the tests for the part you changed. GitHub runs all of them on every pull request, on
  Linux and Windows.
- Say in the description what you changed and how you checked it. A screenshot helps for
  anything visible.
- Don't commit build output (`dist/`, `phone-app/build/`), editor settings or tool settings
  such as `.claude/`.

## Rules the code keeps

Fotonido looks after people's only copy of their photos, so a few rules are not up for change
without a discussion first. They are in [PLAN.md](PLAN.md#safety-rules-the-code-must-keep). In
short: a photo counts as backed up only after its SHA-256 matches and it is safely on the disk,
"Free up space" removes only what the computer has just re-checked, and nothing leaves the home
network.

## Writing style

Messages people see are short and plain: "Can't reach your computer", not "Connection error
(ECONNREFUSED)". Every new sentence goes in `en.json` first. Leave the other languages to native
speakers if you don't speak them; the test only needs the key to exist in each file, so copy the
English sentence there and mention it in your pull request.

## Code of conduct

Everyone taking part agrees to the [code of conduct](CODE_OF_CONDUCT.md).

## License

By sending a pull request you agree that your contribution is released under the project's
[MIT license](LICENSE).
