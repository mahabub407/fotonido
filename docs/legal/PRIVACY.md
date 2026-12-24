# Privacy Policy

Effective date: December 24, 2026

This policy explains what Fotonido does with your information. It covers the Fotonido
phone app for Android and iPhone, the browser page that a phone opens from the QR code, the
Fotonido program for Windows, Mac and Linux (together "the app"), and the Fotonido website.

Fotonido is made by [DEVELOPER NAME] ("we", "us"). You can reach us at [CONTACT EMAIL].

## The short version

- Your photos and videos go from your phone to **your own computer** over your home network.
  They are never sent to us, and we have no server that could receive them.
- The app has no accounts, no ads, no analytics of its own and no tracking.
- On Android, the part of the app that reads the QR code is Google ML Kit. It sends Google
  technical information about how that scanner runs (see "Google ML Kit" below). It does not
  send your photos.
- Everything the app saves stays on your phone and your computer, and you can delete it.

## What the app handles, and where it goes

### Your photos and videos

With your permission, the phone app reads the photos and videos on your phone so it can copy them
to the computer you connected. This includes the information stored inside each file, such as the
date, the camera model and, if your camera saved it, the place where the photo was taken. On
Android the app asks for permission to read that place information (ACCESS_MEDIA_LOCATION) so that
the copies on your computer keep it, as the originals do.

The files are sent only to the computer you connected by scanning its QR code, over your local
network. The phone app uses an encrypted connection (HTTPS) that only works with that one computer.
The browser page uses an unencrypted connection (HTTP) on your local network, because browsers
cannot trust a home computer's certificate. Someone already on your network could, with effort,
see files sent from the browser page. The computer program can turn the browser page off.

### Information about each file

To avoid copying the same file twice and to check that each copy is complete, the phone sends your
computer, for each photo or video: its file name, size, the dates it was taken and last changed,
the phone's internal ID for it, and a SHA-256 fingerprint (a checksum calculated from the file).
Your computer keeps these in a list next to your backups.

### Your phone's name

When you connect a phone, you choose a name for it (for example "Rina's phone"). The phone sends
that name, and whether it is an Android phone, an iPhone or a browser, to your computer. The
computer shows it in its list of phones and uses it as the name of the folder for that phone's
photos.

### The camera

The phone app uses the camera only to read the QR code on your computer's screen. Camera images are
processed on the phone. They are not saved and not sent anywhere.

### Finding your computer on the network

If your computer's address on your home network changes, the phone app looks for it by contacting
other addresses on the same local network and checking for your computer's certificate. It does
not send your files or your phone's name to any device other than your computer.

### Google ML Kit (Android QR scanner)

The Android phone app uses Google ML Kit, through the open-source mobile_scanner library, to read
QR codes. According to Google, ML Kit sends Google information for diagnostics and usage
analytics: device information (such as manufacturer, model, operating system version), the app's
package name and version, an identifier for the installation or device, performance and error
information, and settings such as image size. Google says it encrypts this information in transit
and does not transfer it to third parties. ML Kit does not send your photos or the QR code to us.
Google's description is at https://developers.google.com/ml-kit/android-data-disclosure and its
privacy policy is at https://policies.google.com/privacy.

## This website

The Fotonido website is a set of plain pages. It uses no cookies, no analytics, no advertising, no
tracking and no fonts or scripts from other sites, and it does not ask for any information.

The website and the download files are hosted by GitHub (GitHub Pages and GitHub Releases). Like
any web host, GitHub receives your IP address and browser details when you open a page or download
a file, and may keep them in its server logs for security and operations. GitHub handles that
information under the GitHub General Privacy Statement:
https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement. We do not
get those logs. See also the Cookie notice on the website.

## What is saved, and where

**On your phone (app):** the name and network address of your computer, its certificate
fingerprint, a private access key for it, your settings (backup only while charging, how many days
to keep recent photos, language), and a list of the IDs and fingerprints of the photos already
backed up. Uninstalling the app deletes these.

**On your phone (browser page):** your browser stores the computer's details, the access key and
your language choice in its local storage for that page. Clearing the site's data deletes them.

**On your computer:** the copied photos and videos in the backup folder you choose; the list of file
information described above; a settings file with the backup folder, the QR code secret, your
settings and the list of connected phones (ID, name, type, a scrambled form of its access key, when
it was added and last seen); the computer's own certificate and key for encrypted connections; and
a log file with events such as a phone being added and errors, which may include file names. You
can delete any of these at any time. Removing a phone in the program stops it from backing up.

We cannot see, access or delete anything on your phone or computer, because none of it is sent to
us.

## What we collect

We do not collect, store, sell or share any personal information. We do not receive your photos,
your file information, your phone's name or your settings. Google's handling of the ML Kit
information described above is covered by Google's privacy policy.

If you email us, we receive your email address and whatever you write, and use them only to answer
you. We delete them when they are no longer needed for that.

## Freeing up space

"Free up space" deletes photos and videos from your phone only after you confirm on the phone, and
only those that your computer has just re-checked. On Android 11 and later they go to the phone's
trash for 30 days; on iPhone to Recently Deleted. The copies on your computer are not touched.

## Children

The app is not directed at children under 13, and we do not knowingly collect information from
anyone, including children.

## Your choices and rights

You decide which photos the app may read (Android and iPhone both let you allow only selected
photos), and you can withdraw permissions in your phone's settings at any time. Because we hold no
personal information about you, there is nothing for us to give you a copy of, correct or delete.
You can delete everything the app saved by uninstalling it and deleting the backup folder and the
program's settings on your computer. Depending on where you live, you may have rights under data
protection laws such as the GDPR; you can contact us with any question about them.

## Security

The phone app uses encrypted connections pinned to your computer's certificate, and a phone needs
the secret in your computer's QR code to connect. The computer program only answers devices on your
local network. No method of storing or sending information is completely secure, and the copies on
your computer are only as safe as that computer. Please keep your computer protected and keep
other copies of photos that matter to you.

## Changes to this policy

If this policy changes, we will update it in the app and change the effective date above.

## Contact

[DEVELOPER NAME], [CONTACT EMAIL]
