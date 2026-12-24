// Every word the app shows, in English and Bangla.
const Map<String, Map<String, String>> _text = {
  'en': {
    'appName': 'Keep My Photos',
    'welcomeTitle': 'Keep your photos safe on your own computer',
    'welcomeBody': 'No cloud and no monthly fee. Your photos copy to your computer over your home Wi-Fi.',
    'step1': 'On your computer, open Keep My Photos. It shows a QR code.',
    'step2': 'Tap the button below and point this phone at the code.',
    'scanButton': 'Scan the code on my computer',
    'scanTitle': 'Point at the QR code on your computer',
    'scanBad': 'That is not a Keep My Photos code. Try the code on your computer screen.',
    'cameraDenied': 'The camera is off for this app. Turn it on in your phone settings to scan the code.',
    'nameTitle': 'Connect to {computer}',
    'nameLabel': 'Name for this phone',
    'connect': 'Connect',
    'connecting': 'Connecting…',
    'cantReach': "Can't reach your computer. Check that it's on, that Keep My Photos is running, and that this phone is on the same Wi-Fi.",
    'needPhotos': 'Keep My Photos needs to see your photos to copy them. Allow it on the next screen.',
    'allowPhotos': 'Allow access to photos',
    'photosDenied': 'Access to photos is off. Turn it on in your phone settings so your photos can be copied.',
    'openSettings': 'Open settings',
    'limited': 'You allowed only some photos. Only those will be backed up.',
    'safeOf': '{safe} of {total}',
    'safeOn': 'photos and videos are safe on {computer}',
    'allSafe': 'Everything is safe on {computer}',
    'backupNow': 'Back up now',
    'stop': 'Stop',
    'checking': 'Checking your photos…',
    'copying': 'Copying {n} of {total}',
    'lastBackup': 'Last backup: {when}',
    'never': 'not yet',
    'justNow': 'just now',
    'minutesAgo': '{n} min ago',
    'hoursAgo': '{n} hours ago',
    'daysAgo': '{n} days ago',
    'auto': 'Backs up by itself on home Wi-Fi.',
    'autoIos': 'iPhone decides when apps may work in the background, so open the app now and then to back up.',
    'offline': "Can't reach {computer}. It will try again on home Wi-Fi.",
    'notPaired': 'This phone was removed from the computer. Scan the code again.',
    'diskFull': 'Your computer is nearly full. Free up space on it, then try again.',
    'wrongComputer': 'Another computer answered. Scan the code on your own computer again.',
    'freeUp': 'Free up space',
    'freeChecking': 'Asking {computer} to check each photo…',
    'freeNone': 'Nothing to remove yet. Only photos older than {days} days that are safe on your computer can be removed.',
    'freeOffer': 'You can free {size} by removing {n} photos and videos older than {days} days. They stay safe on {computer}.',
    'freeConfirm': 'Your phone will ask you to confirm.',
    'freeGo': 'Free up {size}',
    'freeDone': 'Removed {n} photos and videos from this phone.',
    'freeTrash': 'They are in your phone\'s trash for 30 days, in case you change your mind.',
    'cancel': 'Cancel',
    'ok': 'OK',
    'settings': 'Settings',
    'chargingOnly': 'Only back up while charging',
    'keepDays': 'Keep the last {days} days of photos on the phone',
    'language': 'Language',
    'disconnect': 'Disconnect from {computer}',
    'disconnectConfirm': 'Disconnect this phone? Photos already copied stay on the computer.',
    'cloudSkipped': 'Photos stored only in iCloud are skipped.',
  },
  'bn': {
    'appName': 'Keep My Photos',
    'welcomeTitle': 'আপনার ছবি নিজের কম্পিউটারে নিরাপদে রাখুন',
    'welcomeBody': 'কোনো ক্লাউড নেই, মাসিক খরচ নেই। বাসার Wi-Fi দিয়ে ছবি আপনার কম্পিউটারে কপি হয়।',
    'step1': 'কম্পিউটারে Keep My Photos খুলুন। সেখানে একটি QR কোড দেখাবে।',
    'step2': 'নিচের বোতাম চাপুন আর ফোনটি কোডের দিকে ধরুন।',
    'scanButton': 'কম্পিউটারের কোড স্ক্যান করুন',
    'scanTitle': 'কম্পিউটারের QR কোডের দিকে ধরুন',
    'scanBad': 'এটা Keep My Photos-এর কোড নয়। কম্পিউটারের পর্দার কোডটি স্ক্যান করুন।',
    'cameraDenied': 'এই অ্যাপের জন্য ক্যামেরা বন্ধ আছে। কোড স্ক্যান করতে ফোনের সেটিংসে চালু করুন।',
    'nameTitle': '{computer}-এর সাথে যুক্ত করুন',
    'nameLabel': 'এই ফোনের নাম',
    'connect': 'যুক্ত করুন',
    'connecting': 'যুক্ত হচ্ছে…',
    'cantReach': 'কম্পিউটারের সাথে যোগাযোগ হচ্ছে না। দেখুন কম্পিউটার চালু আছে কি না, Keep My Photos চলছে কি না, আর ফোন একই Wi-Fi-তে আছে কি না।',
    'needPhotos': 'ছবি কপি করতে Keep My Photos-এর আপনার ছবি দেখা দরকার। পরের পর্দায় অনুমতি দিন।',
    'allowPhotos': 'ছবি দেখার অনুমতি দিন',
    'photosDenied': 'ছবি দেখার অনুমতি বন্ধ আছে। ছবি কপি করতে ফোনের সেটিংসে চালু করুন।',
    'openSettings': 'সেটিংস খুলুন',
    'limited': 'আপনি কিছু ছবির অনুমতি দিয়েছেন। শুধু সেগুলোই ব্যাকআপ হবে।',
    'safeOf': '{total}টির মধ্যে {safe}টি',
    'safeOn': 'ছবি ও ভিডিও {computer}-এ নিরাপদ',
    'allSafe': 'সবকিছু {computer}-এ নিরাপদ',
    'backupNow': 'এখনই ব্যাকআপ করুন',
    'stop': 'থামান',
    'checking': 'আপনার ছবি দেখা হচ্ছে…',
    'copying': '{total}টির মধ্যে {n}টি কপি হচ্ছে',
    'lastBackup': 'শেষ ব্যাকআপ: {when}',
    'never': 'এখনো হয়নি',
    'justNow': 'এইমাত্র',
    'minutesAgo': '{n} মিনিট আগে',
    'hoursAgo': '{n} ঘণ্টা আগে',
    'daysAgo': '{n} দিন আগে',
    'auto': 'বাসার Wi-Fi-তে নিজে থেকে ব্যাকআপ হয়।',
    'autoIos': 'আইফোন ঠিক করে কখন অ্যাপ পেছনে কাজ করবে, তাই মাঝে মাঝে অ্যাপটি খুলে ব্যাকআপ করুন।',
    'offline': '{computer}-এর সাথে যোগাযোগ হচ্ছে না। বাসার Wi-Fi-তে আবার চেষ্টা হবে।',
    'notPaired': 'এই ফোনটি কম্পিউটার থেকে সরানো হয়েছে। আবার কোড স্ক্যান করুন।',
    'diskFull': 'আপনার কম্পিউটার প্রায় ভরে গেছে। সেখানে জায়গা খালি করে আবার চেষ্টা করুন।',
    'wrongComputer': 'অন্য একটি কম্পিউটার সাড়া দিয়েছে। নিজের কম্পিউটারের কোড আবার স্ক্যান করুন।',
    'freeUp': 'জায়গা খালি করুন',
    'freeChecking': '{computer}-কে প্রতিটি ছবি যাচাই করতে বলা হচ্ছে…',
    'freeNone': 'এখনো সরানোর মতো কিছু নেই। শুধু {days} দিনের বেশি পুরোনো আর কম্পিউটারে নিরাপদ ছবি সরানো যায়।',
    'freeOffer': '{days} দিনের বেশি পুরোনো {n}টি ছবি ও ভিডিও সরিয়ে {size} খালি করা যায়। এগুলো {computer}-এ নিরাপদ থাকবে।',
    'freeConfirm': 'আপনার ফোন নিশ্চিত হতে চাইবে।',
    'freeGo': '{size} খালি করুন',
    'freeDone': 'এই ফোন থেকে {n}টি ছবি ও ভিডিও সরানো হয়েছে।',
    'freeTrash': 'মত বদলালে ৩০ দিন পর্যন্ত এগুলো ফোনের ট্র্যাশে থাকবে।',
    'cancel': 'বাতিল',
    'ok': 'ঠিক আছে',
    'settings': 'সেটিংস',
    'chargingOnly': 'শুধু চার্জে থাকার সময় ব্যাকআপ',
    'keepDays': 'ফোনে শেষ {days} দিনের ছবি রাখুন',
    'language': 'ভাষা',
    'disconnect': '{computer} থেকে বিচ্ছিন্ন করুন',
    'disconnectConfirm': 'এই ফোন বিচ্ছিন্ন করবেন? আগে কপি হওয়া ছবি কম্পিউটারেই থাকবে।',
    'cloudSkipped': 'শুধু iCloud-এ থাকা ছবি বাদ দেওয়া হয়।',
  },
};

class T {
  T(this.lang);
  final String lang;

  String call(String key, [Map<String, Object>? vars]) {
    var s = _text[lang]?[key] ?? _text['en']![key] ?? key;
    vars?.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
    return s;
  }

  /// 12345 -> 12,345
  String n(int v) => v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

  String size(int bytes) {
    if (bytes >= 1e9) return '${(bytes / 1e9).toStringAsFixed(1)} GB';
    if (bytes >= 1e6) return '${(bytes / 1e6).toStringAsFixed(0)} MB';
    return '${(bytes / 1e3).ceil()} KB';
  }

  String ago(int ms) {
    if (ms == 0) return call('never');
    final m = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms)).inMinutes;
    if (m < 2) return call('justNow');
    if (m < 60) return call('minutesAgo', {'n': m});
    if (m < 48 * 60) return call('hoursAgo', {'n': m ~/ 60});
    return call('daysAgo', {'n': m ~/ 1440});
  }

  static List<String> get languages => _text.keys.toList();
  static bool hasKey(String lang, String key) => _text[lang]?.containsKey(key) ?? false;
}
