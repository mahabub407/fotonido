(function () {
  "use strict";
  var token = document.querySelector('meta[name="admin-token"]').content;
  var I = window.KMPi18n;
  var t = function (k, v) { return I.t(k, v); };
  var state = null;
  var langChoice = "";
  var host = "";
  var qrVersion = 0;
  var $ = function (id) { return document.getElementById(id); };

  function api(path, body) {
    return fetch(path, {
      method: body ? "POST" : "GET",
      headers: body ? { "X-Admin-Token": token, "Content-Type": "application/json" } : { "X-Admin-Token": token },
      body: body ? JSON.stringify(body) : undefined
    }).then(function (r) {
      return r.json().catch(function () { return {}; }).then(function (j) {
        if (!r.ok) throw new Error(j.message || ("error " + r.status));
        return j;
      });
    });
  }
  function size(b) {
    if (b >= 1e12) return I.number((b / 1e12).toFixed(1)) + " TB";
    if (b >= 1e9) return I.number((b / 1e9).toFixed(1)) + " GB";
    return I.number(Math.round(b / 1e6)) + " MB";
  }
  function ago(ms) {
    var m = Math.floor((Date.now() - ms) / 60000);
    if (m < 2) return t("justNow");
    if (m < 60) return t("minutesAgo", { n: I.number(m) });
    if (m < 60 * 48) return t("hoursAgo", { n: I.number(Math.floor(m / 60)) });
    return t("daysAgo", { n: I.number(Math.floor(m / 1440)) });
  }
  function setQR() {
    $("qr").src = "/admin/qr.png?t=" + encodeURIComponent(token) + "&host=" + encodeURIComponent(host) + "&v=" + qrVersion;
  }
  function pill(kind, text) {
    $("pill").className = "pill " + kind;
    $("pill-text").textContent = text;
  }
  function render() {
    var s = state;
    var addrs = s.addresses || [];
    $("no-net").hidden = addrs.length > 0;
    $("qr").hidden = addrs.length === 0;
    if (addrs.length && addrs.indexOf(host) < 0) { host = addrs[0]; setQR(); }
    $("address").textContent = host || "—";
    $("addr-other-wrap").hidden = addrs.length < 2;
    var sel = $("addr-select");
    if (sel.options.length !== addrs.length) {
      sel.innerHTML = "";
      addrs.forEach(function (a) { var o = document.createElement("option"); o.value = a; o.textContent = a; sel.appendChild(o); });
    }
    sel.value = host;

    $("count").textContent = I.number(s.files);
    var total = s.bytes + (s.freeBytes || 0);
    $("meter-used").style.width = total ? Math.max(1, Math.round(100 * s.bytes / total)) + "%" : "0";
    $("used").textContent = t("storageUsed", { size: size(s.bytes) });
    var low = s.freeBytes > 0 && s.freeBytes < 2e9;
    $("free").textContent = s.freeBytes ? t(low ? "lowSpace" : "storageFree", { size: size(s.freeBytes) }) : "";
    $("free").className = low ? "warn" : "";
    $("folder").textContent = s.backupDir;
    $("autostart").checked = s.autostart;
    $("allow-browser").checked = s.allowBrowser;

    var names = {};
    s.phones.forEach(function (p) { names[p.id] = p.name; });
    var up = (s.uploads || []).filter(function (u) { return u.offset > 0 && u.offset < u.size; });
    if (up.length) {
      var u = up[0];
      pill("busy", t("backingUp"));
      $("receiving").hidden = false;
      $("receiving").textContent = t("receiving", { name: u.name, phone: names[u.device] || "" });
      $("progress-wrap").hidden = false;
      $("progress").style.width = Math.round(100 * u.offset / Math.max(1, u.size)) + "%";
    } else {
      $("receiving").hidden = true;
      $("progress-wrap").hidden = true;
      if (!addrs.length) pill("bad", t("noNetwork").split(".")[0]);
      else if (s.phones.length && s.files) pill("ok", t("allBackedUp"));
      else pill("", t("waitingForPhone"));
    }

    $("no-phones").hidden = s.phones.length > 0;
    var ul = $("phones");
    ul.innerHTML = "";
    s.phones.forEach(function (p) {
      var li = document.createElement("li");
      var info = document.createElement("div");
      var name = document.createElement("span");
      name.className = "phone-name";
      name.textContent = p.name;
      info.appendChild(name);
      if (p.platform === "browser") {
        var tag = document.createElement("span");
        tag.className = "tag";
        tag.textContent = t("viaBrowser");
        info.appendChild(tag);
      }
      var sub = document.createElement("div");
      sub.className = "muted small";
      sub.textContent = t("savedCount", { n: I.number(p.files) }) + " · " + t("lastSeen", { when: ago(p.lastSeen) });
      info.appendChild(sub);
      var btn = document.createElement("button");
      btn.className = "btn";
      btn.type = "button";
      btn.textContent = t("remove");
      btn.onclick = function () {
        if (confirm(t("removePhoneConfirm", { phone: p.name }))) api("/admin/remove-phone", { id: p.id }).then(refresh);
      };
      li.appendChild(info); li.appendChild(btn);
      ul.appendChild(li);
    });
  }
  var failures = 0;
  function refresh() {
    return api("/admin/state").then(function (s) {
      failures = 0;
      state = s;
      render();
    }).catch(function () {
      failures++;
      if (failures === 3) pill("bad", t("lostConnection"));
    });
  }

  $("lang-select").onchange = function () {
    langChoice = this.value;
    api("/admin/settings", { language: langChoice });
    I.use(langChoice).then(function () { I.fillSelect($("lang-select"), langChoice); if (state) render(); });
  };
  $("addr-select").onchange = function () { host = this.value; setQR(); render(); };
  $("open-folder").onclick = function () { api("/admin/open-folder", {}); };
  $("change-folder").onclick = function () { $("folder-form").hidden = false; $("folder-input").value = state ? state.backupDir : ""; $("folder-input").focus(); };
  $("folder-cancel").onclick = function () { $("folder-form").hidden = true; $("folder-error").hidden = true; };
  $("folder-form").onsubmit = function (e) {
    e.preventDefault();
    api("/admin/settings", { backupDir: $("folder-input").value }).then(function () {
      $("folder-form").hidden = true; $("folder-error").hidden = true; refresh();
    }).catch(function (err) { $("folder-error").textContent = err.message; $("folder-error").hidden = false; });
  };
  $("autostart").onchange = function () { api("/admin/settings", { autostart: this.checked }).catch(function (e) { alert(e.message); }).then(refresh); };
  $("allow-browser").onchange = function () { api("/admin/settings", { allowBrowser: this.checked }).then(refresh); };
  $("new-code").onclick = function () { api("/admin/new-code", {}).then(function () { qrVersion++; setQR(); }); };
  $("quit").onclick = function () {
    if (confirm(t("quitConfirm"))) api("/admin/quit", {}).then(function () { $("stopped").hidden = false; });
  };

  I.ready
    .then(function () { return api("/admin/state"); })
    .then(function (s) { state = s; langChoice = s.language || ""; return I.use(langChoice); })
    .then(function () { I.fillSelect($("lang-select"), langChoice); render(); if (!$("qr").src) setQR(); })
    .catch(function () { refresh(); });
  setInterval(function () { if (!document.hidden) refresh(); }, 2000);
})();
