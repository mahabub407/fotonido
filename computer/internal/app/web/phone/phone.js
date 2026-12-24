// Keep My Photos: the no-install phone page. Plain JavaScript, no libraries, so it stays
// light on old phones. Files are read in small pieces and never held in memory whole.
(function () {
  "use strict";

  var CHUNK = 4 * 1024 * 1024; // 4 MB pieces: small enough for weak Wi-Fi and old phones
  var STORE_KEY = "kmp-connection";
  var $ = function (id) { return document.getElementById(id); };
  var I = window.KMPi18n;
  var langChoice = localStorage.getItem("kmp-lang") || "";
  var conn = load();
  var pending = parseHash();
  var job = null;

  var t = function (k, v) { return I.t(k, v); };
  var screen = "scan";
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
    screen = name;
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
    if (pending && (!conn || conn.fp !== pending.fp)) {
      $("pair-body").textContent = t("connectBody", { computer: pending.n || "" });
      $("phone-name").value = defaultName();
      show("pair");
      return;
    }
    if (!conn) { show("scan"); return; }
    $("home-computer").textContent = t("connectedTo", { computer: conn.computer });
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
  $("menu-btn").onclick = function () { I.fillSelect($("lang-select"), langChoice); $("sheet").hidden = false; };
  $("sheet-close").onclick = function () { $("sheet").hidden = true; };
  $("sheet").onclick = function (e) { if (e.target === this) this.hidden = true; };
  $("lang-select").onchange = function () {
    langChoice = this.value;
    if (langChoice) localStorage.setItem("kmp-lang", langChoice); else localStorage.removeItem("kmp-lang");
    I.use(langChoice).then(function () { I.fillSelect($("lang-select"), langChoice); refreshText(); });
  };
  $("forget-btn").onclick = function () { if (confirm(t("disconnectConfirm"))) { save(null); $("sheet").hidden = true; start(); } };

  // Words built from numbers or names are redrawn after a language change.
  function refreshText() {
    if (screen === "pair" || screen === "home" || screen === "scan") start();
    if (screen === "work" && job) progress(job, job.files.length);
    if (screen === "done" && job) finishText(job);
  }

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
    $("ring").style.strokeDashoffset = String(CIRC);
    $("pct").textContent = I.number(0) + "%";
    $("work-count").textContent = "";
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
      $("work-title").textContent = t("backingUp");
      progress(j, files.length);
      var c2 = Promise.resolve();
      todo.forEach(function (f) {
        c2 = c2.then(function () {
          if (j.stopped) return;
          j.sending = true;
          return sendFile(j, f).then(function () { j.sending = false; j.sent++; progress(j, files.length); });
        });
      });
      return c2;
    }).then(function () {
      finishText(j);
      show("done");
    }).catch(fail);
  }

  var CIRC = 326.7;
  function progress(j, total) {
    var count = j.sent + j.skipped;
    var frac = j.totalBytes ? j.doneBytes / j.totalBytes : count / Math.max(1, total);
    var pct = Math.min(100, Math.round(frac * 100));
    $("ring").style.strokeDashoffset = String(CIRC * (1 - pct / 100));
    $("pct").textContent = I.number(pct) + "%";
    $("work-count").textContent = t("copying", { n: I.number(Math.min(total, count + (j.sending ? 1 : 0))), total: I.number(total) });
  }
  function finishText(j) {
    if (j.stopped) {
      $("done-title").textContent = t("stoppedTitle");
      $("done-detail").textContent = t("stoppedBody", { n: I.number(j.sent) });
    } else {
      $("done-title").textContent = t("doneTitle");
      var body = j.sent ? t("doneBody", { n: I.number(j.sent), computer: conn.computer }) : t("doneNoneBody", { computer: conn.computer });
      if (j.skipped && j.sent) body += " " + t("skipped", { n: I.number(j.skipped) });
      $("done-detail").textContent = body;
    }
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
      if ($("work-title").textContent !== t("backingUp")) $("work-title").textContent = t("backingUp");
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

  I.ready.then(function () { return I.use(langChoice); }).catch(function () {}).then(start);
})();
