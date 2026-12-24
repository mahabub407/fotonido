// Keep My Photos: the no-install phone page. Plain JavaScript, no libraries, so it stays
// light on old phones. Files are read in small pieces and never held in memory whole.
(function () {
  "use strict";

  var TEXT = {
    en: {
      welcome: "Connect this phone",
      pairHelp: "Your photos will be copied to",
      nameLabel: "Name for this phone",
      connect: "Connect",
      scanFirst: "Scan the code first",
      scanFirstHelp: "Open Keep My Photos on your computer, then point this phone's camera at the QR code on its screen.",
      connectedTo: "Connected to",
      backup: "Back up my photos",
      pickHelp: "Choose the photos and videos to keep. Photos already on the computer are skipped.",
      appTip: "For automatic backups, and to free up space on this phone, use the Keep My Photos app.",
      checking: "Checking…",
      sending: "Copying to your computer",
      keepOpen: "Keep this page open and the screen on until it finishes.",
      stop: "Stop",
      doneTitle: "{n} photos and videos are safe on {computer}",
      doneNone: "Everything you chose was already safe on {computer}",
      doneSkipped: "{n} were already there, so they were skipped.",
      stoppedTitle: "Stopped. {n} copied so far.",
      more: "Back up more",
      problem: "Something went wrong",
      tryAgain: "Try again",
      back: "Back",
      forget: "Disconnect this phone",
      forgetConfirm: "Disconnect this phone from the computer? Photos already copied stay there.",
      cantReach: "Can't reach your computer. Check that it's on, that Keep My Photos is running, and that this phone is on the same Wi-Fi.",
      retrying: "Can't reach the computer. Trying again in {s} seconds…",
      notPaired: "This phone isn't connected any more. Scan the QR code on the computer again.",
      defaultAndroid: "Android phone",
      defaultIphone: "iPhone",
      defaultPhone: "My phone",
      waitingTitle: "Waiting for the computer…",
      of: "of"
    },
    bn: {
      welcome: "এই ফোন যুক্ত করুন",
      pairHelp: "আপনার ছবি কপি হবে এখানে",
      nameLabel: "এই ফোনের নাম",
      connect: "যুক্ত করুন",
      scanFirst: "আগে কোডটি স্ক্যান করুন",
      scanFirstHelp: "কম্পিউটারে Keep My Photos খুলুন, তারপর এই ফোনের ক্যামেরা দিয়ে পর্দার QR কোডটি স্ক্যান করুন।",
      connectedTo: "যুক্ত আছে",
      backup: "আমার ছবি ব্যাকআপ করুন",
      pickHelp: "যে ছবি ও ভিডিও রাখতে চান বেছে নিন। কম্পিউটারে আগে থেকে থাকা ছবি বাদ যাবে।",
      appTip: "নিজে থেকে ব্যাকআপ আর ফোনে জায়গা খালি করতে Keep My Photos অ্যাপ ব্যবহার করুন।",
      checking: "দেখা হচ্ছে…",
      sending: "কম্পিউটারে কপি হচ্ছে",
      keepOpen: "শেষ না হওয়া পর্যন্ত এই পাতা খোলা আর পর্দা চালু রাখুন।",
      stop: "থামান",
      doneTitle: "{n}টি ছবি ও ভিডিও {computer}-এ নিরাপদে আছে",
      doneNone: "আপনার বেছে নেওয়া সবকিছু আগে থেকেই {computer}-এ নিরাপদে আছে",
      doneSkipped: "{n}টি আগে থেকেই ছিল, তাই বাদ দেওয়া হয়েছে।",
      stoppedTitle: "থামানো হয়েছে। এ পর্যন্ত {n}টি কপি হয়েছে।",
      more: "আরও ব্যাকআপ করুন",
      problem: "একটা সমস্যা হয়েছে",
      tryAgain: "আবার চেষ্টা করুন",
      back: "ফিরে যান",
      forget: "এই ফোন বিচ্ছিন্ন করুন",
      forgetConfirm: "কম্পিউটার থেকে এই ফোন বিচ্ছিন্ন করবেন? আগে কপি হওয়া ছবি সেখানেই থাকবে।",
      cantReach: "কম্পিউটারের সাথে যোগাযোগ হচ্ছে না। দেখুন কম্পিউটার চালু আছে কি না, Keep My Photos চলছে কি না, আর ফোন একই Wi-Fi-তে আছে কি না।",
      retrying: "কম্পিউটারের সাথে যোগাযোগ হচ্ছে না। {s} সেকেন্ড পরে আবার চেষ্টা হবে…",
      notPaired: "এই ফোন আর যুক্ত নেই। কম্পিউটারের QR কোডটি আবার স্ক্যান করুন।",
      defaultAndroid: "অ্যান্ড্রয়েড ফোন",
      defaultIphone: "আইফোন",
      defaultPhone: "আমার ফোন",
      waitingTitle: "কম্পিউটারের অপেক্ষায়…",
      of: "এর মধ্যে"
    }
  };

  var CHUNK = 4 * 1024 * 1024; // 4 MB pieces: small enough for weak Wi-Fi and old phones
  var STORE_KEY = "kmp-connection";
  var $ = function (id) { return document.getElementById(id); };
  var lang = localStorage.getItem("kmp-lang") || ((navigator.language || "").toLowerCase().indexOf("bn") === 0 ? "bn" : "en");
  var conn = load();
  var pending = parseHash();
  var job = null;

  function t(key, vars) {
    var s = TEXT[lang][key] || TEXT.en[key] || key;
    if (vars) Object.keys(vars).forEach(function (k) { s = s.split("{" + k + "}").join(vars[k]); });
    return s;
  }
  function applyLang() {
    document.documentElement.lang = lang;
    document.querySelectorAll("[data-t]").forEach(function (el) { el.textContent = t(el.getAttribute("data-t")); });
    $("lang").textContent = lang === "en" ? "বাংলা" : "English";
  }
  function load() {
    try { return JSON.parse(localStorage.getItem(STORE_KEY) || "null"); } catch (e) { return null; }
  }
  function save(c) { conn = c; if (c) localStorage.setItem(STORE_KEY, JSON.stringify(c)); else localStorage.removeItem(STORE_KEY); }
  function parseHash() {
    var h = location.hash.replace(/^#/, "");
    if (!h) return null;
    var p = {};
    h.split("&").forEach(function (kv) {
      var i = kv.indexOf("=");
      if (i > 0) p[decodeURIComponent(kv.slice(0, i))] = decodeURIComponent(kv.slice(i + 1).replace(/\+/g, " "));
    });
    // Remove the secret from the address bar and history.
    try { history.replaceState(null, "", location.pathname); } catch (e) { /* old browser */ }
    return p.k ? p : null;
  }
  function show(name) {
    ["pair", "scan", "home", "work", "done", "error"].forEach(function (s) { $("screen-" + s).hidden = s !== name; });
    $("forget-btn").hidden = !conn || name === "work";
  }
  function defaultName() {
    var ua = navigator.userAgent;
    if (/iPhone|iPad/.test(ua)) return t("defaultIphone");
    if (/Android/.test(ua)) return t("defaultAndroid");
    return t("defaultPhone");
  }
  function sizeText(b) {
    if (b >= 1e9) return (b / 1e9).toFixed(1) + " GB";
    if (b >= 1e6) return (b / 1e6).toFixed(1) + " MB";
    return Math.max(1, Math.round(b / 1e3)) + " KB";
  }

  // ---- Talking to the computer ----
  function ApiError(status, kind, message) { this.status = status; this.kind = kind; this.message = message; }
  function api(method, path, body, headers, timeoutMs) {
    var ctl = window.AbortController ? new AbortController() : null;
    var timer = ctl ? setTimeout(function () { ctl.abort(); }, timeoutMs || 30000) : null;
    var h = headers || {};
    if (conn && conn.token) h.Authorization = "Bearer " + conn.token;
    var isBlob = body instanceof Blob;
    if (body && !isBlob) h["Content-Type"] = "application/json";
    return fetch(path, {
      method: method, headers: h, cache: "no-store",
      body: body ? (isBlob ? body : JSON.stringify(body)) : undefined,
      signal: ctl ? ctl.signal : undefined
    }).then(function (r) {
      if (timer) clearTimeout(timer);
      return r.json().catch(function () { return {}; }).then(function (j) {
        if (!r.ok) throw new ApiError(r.status, j.error || "http", j.message || ("HTTP " + r.status));
        return j;
      });
    }, function (err) {
      if (timer) clearTimeout(timer);
      throw new ApiError(0, "network", String(err && err.message || err));
    });
  }

  // ---- Screens ----
  function start() {
    applyLang();
    if (pending && (!conn || conn.fp !== pending.fp)) {
      $("pair-computer").textContent = pending.n || "";
      $("phone-name").value = defaultName();
      show("pair");
      return;
    }
    if (!conn) { show("scan"); return; }
    $("home-computer").textContent = conn.computer;
    show("home");
  }

  $("pair-btn").onclick = function () {
    var btn = this;
    btn.disabled = true;
    $("pair-error").hidden = true;
    api("POST", "/api/v1/pair", { secret: pending.k, name: $("phone-name").value, platform: "browser" })
      .then(function (r) {
        save({ token: r.token, deviceId: r.deviceId, name: r.deviceName, computer: r.computer, fp: r.fingerprint });
        pending = null;
        start();
      })
      .catch(function (e) {
        $("pair-error").textContent = e.status === 0 ? t("cantReach") : e.message;
        $("pair-error").hidden = false;
      })
      .then(function () { btn.disabled = false; });
  };

  $("pick-btn").onclick = function () { $("picker").value = ""; $("picker").click(); };
  $("picker").onchange = function () {
    var files = Array.prototype.slice.call(this.files || []);
    if (files.length) run(files);
  };
  $("again-btn").onclick = function () { start(); };
  $("home-btn").onclick = function () { start(); };
  $("retry-btn").onclick = function () { if (job && job.files) run(job.files); else start(); };
  $("stop-btn").onclick = function () { if (job) job.stopped = true; };
  $("lang").onclick = function () { lang = lang === "en" ? "bn" : "en"; localStorage.setItem("kmp-lang", lang); applyLang(); };
  $("forget-btn").onclick = function () { if (confirm(t("forgetConfirm"))) { save(null); start(); } };

  function fail(e) {
    if (e && e.kind === "not_paired") { save(null); }
    $("error-text").textContent = !e ? "" : e.status === 0 ? t("cantReach") : e.kind === "not_paired" ? t("notPaired") : e.message;
    show("error");
  }

  // ---- The backup itself ----
  function run(files) {
    job = { files: files, stopped: false, sent: 0, skipped: 0, doneBytes: 0, totalBytes: 0 };
    var j = job;
    $("work-title").textContent = t("checking");
    $("done-n").textContent = "0";
    $("total-n").textContent = String(files.length);
    $("bar").style.width = "0%";
    $("work-detail").textContent = "";
    show("work");

    var todo = [];
    // Ask the computer which ones it already has, 500 at a time.
    var batches = [];
    for (var i = 0; i < files.length; i += 500) batches.push(files.slice(i, i + 500));
    var chain = Promise.resolve();
    batches.forEach(function (batch) {
      chain = chain.then(function () {
        if (j.stopped) return;
        var items = batch.map(function (f) { return { id: f.name, name: f.name, size: f.size, modified: 0 }; });
        return withRetry(j, function () { return api("POST", "/api/v1/check", { items: items }); }).then(function (r) {
          var have = {};
          (r.have || []).forEach(function (id) { have[id] = true; });
          batch.forEach(function (f) { if (have[f.name]) j.skipped++; else todo.push(f); });
        });
      });
    });
    chain.then(function () {
      j.totalBytes = todo.reduce(function (a, f) { return a + f.size; }, 0);
      $("work-title").textContent = t("sending");
      progress(j, files.length);
      var c2 = Promise.resolve();
      todo.forEach(function (f) {
        c2 = c2.then(function () {
          if (j.stopped) return;
          return sendFile(j, f).then(function () { j.sent++; progress(j, files.length); });
        });
      });
      return c2;
    }).then(function () {
      if (j.stopped) {
        $("done-title").textContent = t("stoppedTitle", { n: j.sent });
        $("done-detail").textContent = "";
      } else {
        $("done-title").textContent = j.sent ? t("doneTitle", { n: j.sent, computer: conn.computer }) : t("doneNone", { computer: conn.computer });
        $("done-detail").textContent = j.skipped && j.sent ? t("doneSkipped", { n: j.skipped }) : "";
      }
      show("done");
    }).catch(fail);
  }

  function progress(j, total) {
    var count = j.sent + j.skipped;
    $("done-n").textContent = String(count);
    $("total-n").textContent = String(total);
    var frac = j.totalBytes ? j.doneBytes / j.totalBytes : count / Math.max(1, total);
    $("bar").style.width = Math.min(100, Math.round(frac * 100)) + "%";
  }

  // Retries network trouble (the computer asleep, Wi-Fi dropping) for about 10 minutes.
  function withRetry(j, fn) {
    var attempt = 0;
    function go() {
      return fn().catch(function (e) {
        var retryable = e.status === 0 || e.status >= 500 && e.status !== 507;
        if (!retryable || j.stopped || attempt >= 25) throw e;
        attempt++;
        var wait = Math.min(30, Math.pow(2, Math.min(attempt, 5)));
        $("work-detail").textContent = t("retrying", { s: wait });
        return new Promise(function (res) { setTimeout(res, wait * 1000); }).then(go);
      });
    }
    return go();
  }

  function sendFile(j, f) {
    var meta = { id: f.name, name: f.name, size: f.size, modified: 0, taken: f.lastModified || 0 };
    var counted = 0;
    var damagedOnce = false;
    var fails = 0;
    function begin() {
      return withRetry(j, function () { return api("POST", "/api/v1/uploads", meta); });
    }
    function sendFrom(r) {
      if (r.done || j.stopped) { j.doneBytes += f.size - counted; return; }
      var off = r.offset;
      if (off > counted) { j.doneBytes += off - counted; counted = off; }
      $("work-detail").textContent = f.name + " · " + sizeText(f.size);
      var piece = f.slice(off, Math.min(f.size, off + CHUNK));
      return api("PATCH", "/api/v1/uploads/" + r.uploadId, piece, { "Upload-Offset": String(off), "Content-Type": "application/octet-stream" }, 90000)
        .then(function (res) {
          fails = 0;
          progress(j, j.files.length);
          if (res.done) return sendFrom({ done: true });
          return sendFrom({ uploadId: r.uploadId, offset: res.offset });
        }, function (e) {
          if ((e.status === 409 || e.status === 404 || e.status === 0 || e.status >= 500 && e.status !== 507) && ++fails <= 30 && !j.stopped) {
            // Ask the computer where to carry on from, then continue.
            return new Promise(function (res) { setTimeout(res, e.status === 0 ? 2000 : 0); }).then(begin).then(sendFrom);
          }
          if (e.status === 422 && !damagedOnce) { damagedOnce = true; j.doneBytes -= counted; counted = 0; return begin().then(sendFrom); }
          throw e;
        });
    }
    return begin().then(sendFrom);
  }

  window.addEventListener("beforeunload", function (e) {
    if (job && !job.stopped && !$("screen-work").hidden) { e.preventDefault(); e.returnValue = ""; }
  });

  start();
})();
