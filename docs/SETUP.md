# Set up Keep My Photos

It takes about 5 minutes. You need a computer (Windows, Mac or Linux) and a phone on the same
Wi-Fi.

## 1. On the computer

1. Open the [Releases](../../../releases) page and download the file for your computer:
   - **Windows:** `KeepMyPhotos-Windows.exe` (`KeepMyPhotos-Windows-ARM.exe` for ARM laptops)
   - **Mac:** `KeepMyPhotos-Mac.zip`
   - **Linux:** `keepmyphotos-linux-x64`
2. Open it.
   - **Windows** may say "Windows protected your PC". Click **More info**, then **Run anyway**.
     When Windows asks about the firewall, tick **Private networks** and click **Allow**.
   - **Mac:** double-click the zip, drag **Keep My Photos** to Applications, and open it. If the
     Mac says it can't check the app, open **System Settings → Privacy & Security**, scroll down
     and click **Open Anyway**. If it asks to find devices on your local network, click **Allow**.
   - **Linux:** make it runnable (`chmod +x keepmyphotos-linux-x64`) and run it.
3. A page opens in your browser with a big QR code. Your photos will be saved in
   **Pictures → Phone Backup**. You can change the folder on that page.
4. Tick **Start Keep My Photos when this computer starts**, so backups keep working after a restart.

<img src="screens/computer-start.png" width="560" alt="The computer page with the QR code">

## 2. On the phone

### Fastest: no app (any phone, iPhone included)

1. Make sure the phone is on the same Wi-Fi as the computer.
2. Open the camera and point it at the QR code. Tap the link that appears.
3. Check the phone's name and tap **Connect**.
4. Tap **Back up photos**, choose your photos and videos (on iPhone, tap **Photo Library**,
   then **Select** or a whole album), and keep the page open until you see the green tick.

Next time, open the same page and tap **Back up photos** again: photos already on the computer
are skipped. Tip: add the page to your home screen from the browser's menu.

<img src="screens/phone-page.png" width="240" alt="The phone page"> <img src="screens/phone-page-copying.png" width="240" alt="Copying">

**Another language:** the page follows the phone's language. To pick another one, tap the gear at
the top, then choose from **Language**. The app and the computer page have the same setting.

<img src="screens/phone-page-language.png" width="240" alt="The language setting">

### Automatic: the app (Android now, iPhone later)

1. On the Android phone, download `KeepMyPhotos-Android.apk` from the Releases page and open it.
   Android may ask you to allow installing apps from your browser: allow it for this install.
2. Open **Keep My Photos**, tap **Scan QR code**, and point the phone at the code.
3. Tap **Connect**, then tap **Allow access to photos** and choose **all** photos and videos.
4. That's it. The app backs up now, and again by itself on home Wi-Fi while the phone charges.

**Free up space:** in the app, tap **Free up space**. The computer re-checks every photo first.
Photos from the last 30 days stay on the phone (change this in Settings). The phone asks you to
confirm, and removed photos stay in the phone's trash for 30 days.

## If something doesn't work

| What you see | What to do |
|---|---|
| The phone can't open the page or says it can't reach the computer | Check both are on the same Wi-Fi (not a guest network, not mobile data). On Windows, allow Keep My Photos through the firewall for private networks. |
| The QR page says the computer isn't on a home network | Connect the computer to your Wi-Fi or router cable. |
| Backups stop at night | The computer went to sleep. Set it to stay awake while plugged in. |
| "Your computer is nearly full" | Free up space on the computer, or choose a folder on a bigger drive. |
| "This phone was removed" | Scan the QR code again. |
| A new phone should be added | Scan the same QR code with it. Each phone gets its own folder. |
