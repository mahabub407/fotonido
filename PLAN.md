# Keep My Photos: plan for the first version

Free, open-source photo backup from your phone to a computer you already own, over home Wi-Fi.
No account, no cloud, no monthly fee. iPhone and Android.

## How it feels to use

1. On the computer: download one file and double-click it. A page opens with a big QR code.
2. On the phone: point the camera at the QR code.
   - Right away, with nothing to install, a page opens in the phone's browser with one big
     button, **Back up my photos**. Pick photos, and they copy to the computer.
   - With the Keep My Photos app (Android now, iPhone later), the same QR code pairs the app once.
     After that, new photos copy by themselves whenever the phone is on home Wi-Fi and charging.
3. **Free up space** (app only): removes from the phone only the photos that the computer
   has just re-checked, byte for byte, as safely saved. The phone asks you to confirm first.

Photos land in `Pictures/Phone Backup/<phone name>/<year>/<year-month>/` on the computer,
as the original files (HEIC, JPG, MP4 and so on), so any photo viewer can open them.

## Parts

| Part | Built with | Why |
|---|---|---|
| Computer app | Go, one file per system (Windows, macOS, Linux), no install, no runtime | Double-click and go; tiny; easy to build for every system from one machine |
| Phone page | Plain HTML and JavaScript, served by the computer app | Works on any phone today, iPhone included, with nothing to install |
| Phone app | Flutter (one codebase for Android and iPhone), `photo_manager` and `workmanager` plugins | Automatic backup and safe "free up space" need access to the photo library, which a web page can't have |

## Safety rules the code must keep

- A photo counts as backed up only after the computer has the whole file, its SHA-256 hash
  matches what the phone sent, and the file has been flushed to disk and renamed into place.
- "Free up space" asks the computer to re-read and re-hash each file at that moment. Anything
  missing or changed stays on the phone. The phone's own delete prompt still appears.
- Interrupted uploads resume where they stopped (big videos over weak Wi-Fi).
- Nothing leaves the house. The computer only listens on the home network, and each phone
  needs the secret in the QR code. The app talks to the computer over encrypted HTTPS, locked
  to that one computer's certificate. The no-install browser page uses plain HTTP on the home
  network (browsers can't trust a home computer's certificate without a scary warning), so
  the README says so plainly and the page can be turned off.
- The computer app refuses uploads when its disk is nearly full and says so on the phone.

## Stages (a report after each)

1. **Plan** (this file).
2. **Computer app** (done): receives uploads with resume and hash checks, organises folders,
   shows the QR code and a status page, remembers paired phones, starts with the computer if you
   tick a box. If the home router hands it a new address, the app searches the home network for
   it and recognises it by its certificate.
3. **Phone page and phone app** (done): the no-install page first, then the Flutter app with automatic
   backup, Wi-Fi and charging rules, and free up space.
4. **Testing and setup guide** (done, see TESTING.md and docs/): automated tests of both sides together (a real computer app
   receiving from the real phone code), a low-end phone profile check of the page, and setup
   steps in English and Bangla.
5. **GitHub** (done): a private repo, with no `.claude` files. GitHub's free
   build machines then make the Android install file (APK) and the computer downloads.
6. **New look and languages** (done): a cleaner design for the app, the phone page and the
   computer page, and a Language setting with 33 languages that follows the device by default.
   English is the only language checked by a person; the rest need a native speaker's check.

## What can't be done or tested from here

- No real phones here: the page is tested in a phone-sized browser, and the app's logic with
  automated tests against the real computer app. Real iPhone and Android checks need Mahabub.
- The Android install file can't be built on this machine (Google's Android download site is
  blocked here), so GitHub's build machines will make it.
- An iPhone app needs a Mac and an Apple developer account (about $99 a year) to install
  outside of testing. Until then iPhone users use the no-install page, which can't run in the
  background or free up space.
- Downloads from GitHub aren't signed, so Windows and macOS show a one-time warning. The guide
  shows how to get past it.

## Later ideas (not in the first version)

Second copy to a USB drive, several family phones to one computer (works already, but no
per-person view), backup to a second house, Live Photo video parts, viewing photos from the phone.
