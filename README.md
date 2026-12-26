# Fotonido

**Free photo backup from your phone to a computer you already own, over home Wi-Fi.
No account, no cloud, no monthly fee. Android and iPhone. Works in 33 languages.**

61% of parents surveyed have lost important photos or videos for good. Phones fill up, people
delete photos to make space, and when a phone breaks or is stolen the photos are gone. Cloud
storage costs money every month. The free do-it-yourself options need a home server (Immich), six
technical steps and Android only (Syncthing), or sending files by hand each time (LocalSend).

Fotonido is two small programs:

- **On the computer** (Windows, Mac or Linux): one file you double-click. It shows a QR code
  and saves photos into `Pictures/Phone Backup/<phone name>/<year>/<year-month>/`, as the
  original files.
- **On the phone**: scan the QR code with the camera and back up straight from the browser,
  with nothing to install. Or use the app: it backs up by itself on home Wi-Fi, and its
  **Free up space** button removes from the phone only photos that the computer has just
  re-checked, byte for byte.

| Phone page (no install) | Phone app | Computer |
|---|---|---|
| <img src="docs/screens/phone-page.png" width="200"> | <img src="phone-app/test/screens/3-copying-en.png" width="200"> | <img src="docs/screens/computer.png" width="380"> |

## Get started

Step-by-step guides with pictures: **[English](docs/SETUP.md)** · **[বাংলা](docs/SETUP-bn.md)**

**Languages:** the app, the phone page and the computer page follow the phone's or computer's
language, and anyone can pick another under **Settings → Language**. 33 languages are included:
English, Arabic, Bangla, Chinese (Simplified and Traditional), Dutch, Filipino, French, German,
Greek, Hindi, Indonesian, Italian, Japanese, Korean, Malay, Marathi, Nepali, Persian, Polish,
Portuguese, Romanian, Russian, Spanish, Swahili, Swedish, Tamil, Telugu, Thai, Turkish, Ukrainian,
Urdu and Vietnamese. Every language other than English was machine-translated and still needs a
check by a native speaker: corrections are welcome in `computer/internal/app/web/i18n/`.

1. Download the computer app for your system from the
   [Releases](../../releases) page and open it. A page with a QR code opens in your browser.
2. On your phone, on the same Wi-Fi, point the camera at the QR code.
3. Tap **Connect**, then **Back up my photos**. Or install the Android app
   (`Fotonido-Android.apk` from Releases), open it and tap **Scan the code on my computer**.

## How it keeps your photos safe

- **Nothing is counted as backed up until it really is.** The computer writes each file to a
  temporary name, checks its SHA-256 against what the phone sent, flushes it to the disk, and only
  then moves it into place and records it.
- **Free up space double-checks.** The computer re-reads every file from its disk at that moment.
  The phone then re-reads its own copy too, so a photo edited since its backup is never removed.
  The phone asks you to confirm. Android 11+ puts them in the phone's trash for 30 days, and
  iPhone in Recently Deleted.
- **Big videos survive weak Wi-Fi.** Files travel in 4 MB pieces. If the Wi-Fi drops or the
  computer restarts, the copy continues where it stopped, even days later.
- **Photos never leave the house.** The computer only answers devices on the home network, and
  a phone needs the secret in the QR code to connect. The app talks to the computer over
  encrypted HTTPS, pinned to that one computer's certificate, so another device pretending to be
  your computer is refused.
- **The no-install browser page is not encrypted.** Browsers can't trust a home computer's
  certificate without a frightening warning, so the browser page uses plain HTTP on your home
  Wi-Fi. Anyone already on your Wi-Fi could, with effort, watch those photos go by. The app always
  encrypts, and you can turn the browser page off on the computer.
- **The computer won't fill up.** It keeps 512 MB free and tells the phone when it's full.
- **Duplicates are skipped**, also across phones, after reinstalling the app, and when you pick
  the same photos twice on the browser page.
- **If the router gives the computer a new address**, the app searches the home network for it
  and recognises it by its certificate.

## Limits, honestly

- **Tested here, not yet on real phones.** The computer app, the browser page and the app's
  backup code are tested automatically (see [Testing](TESTING.md)), and the screens are drawn at
  a small phone's size. Real Android phones and iPhones still need checking with the
  [checklist](TESTING.md#on-real-phones).
- **iPhone app:** it builds from this code, but installing it needs a Mac with Xcode and an Apple
  developer account (about $99 a year) to put it on the App Store or TestFlight. Until then, iPhone
  users can use the browser page.
- **iPhone in the background:** iOS decides when apps may run in the background, usually at
  night while charging, and sometimes rarely. Opening the app starts a backup at once.
- **iPhone browser page:** iPhone may convert HEIC photos to JPEG, and may leave out the location,
  when photos are picked in a browser. The app sends the original files.
- **Photos kept only in iCloud** ("Optimise iPhone Storage") are skipped by the app, because they
  are already in iCloud and downloading them would use data.
- **The computer must be on and awake.** Laptops that sleep at night only back up while awake.
- **Unsigned downloads:** Windows and macOS warn about programs from unknown developers the first
  time. The setup guide shows how to open it anyway. Signing needs paid certificates.
- **Live Photos** are saved as the still photo for now.

## Building from source

| Part | Folder | Needs | Test |
|---|---|---|---|
| Computer app | `computer/` | Go 1.26+ | `go test ./...` |
| Phone page | `computer/internal/app/web/phone/` | nothing (plain JavaScript) | `e2e/` with Node 22 |
| Phone app | `phone-app/` | Flutter 3.50 | `flutter test` |

```bash
tools/package.sh v0.1.0                                # computer downloads for every system, into dist/
(cd computer && go build -o ../dist/fotonido-test .)   # needed by the app's tests
(cd phone-app && flutter test && flutter build apk --release)
```

To try the computer app without touching a real install:

```bash
cd computer && go run . --config /tmp/fotonido-dev --backup-dir /tmp/fotonido-photos
```

[CONTRIBUTING.md](CONTRIBUTING.md) has the full steps for each part, including the browser test.

The computer app depends only on Go's standard library, `golang.org/x/sys` and `rsc.io/qr`.

### How the phone and computer talk

| Call | What it does |
|---|---|
| `POST /api/v1/pair` | Uses the QR code's secret to add a phone. Returns the phone's own token. |
| `POST /api/v1/check` | Which of these files are already on the computer, with their SHA-256. |
| `POST /api/v1/uploads` | Starts or resumes a file. Returns where to continue, or "done" if it's already there. |
| `PATCH /api/v1/uploads/{id}` | Sends one piece, with `Upload-Offset`. The last piece finishes the file. |
| `POST /api/v1/verify` | Re-reads files on the computer's disk and returns the ones that match. |

The QR code holds `http://<computer>:8765/#k=<secret>&fp=<certificate SHA-256>&s=8766&n=<name>`.
The part after `#` never leaves the phone in a web request.

## Contributing

Help is welcome, and much of it needs no programming:

- **Check a translation.** 32 of the 33 languages were machine-translated. If you speak one of
  them, fixing what sounds wrong is a great first pull request.
- **Try it on a real phone** and report what happens, using the [checklist](TESTING.md#on-real-phones).
- **Pick up an issue** labelled
  [`good first issue`](../../issues?q=is%3Aopen+label%3A%22good+first+issue%22). Each one says
  where the code is and how to test the change.

Start with [CONTRIBUTING.md](CONTRIBUTING.md). Everyone taking part follows the
[code of conduct](CODE_OF_CONDUCT.md). Security problems go to the
[Security tab](../../security/advisories/new), not a public issue.

## License

MIT. See [LICENSE](LICENSE).
