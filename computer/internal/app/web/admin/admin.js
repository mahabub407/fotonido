(function () {
  "use strict";
  var token = document.querySelector('meta[name="admin-token"]').content;
  var T = window.KMP_TEXT;
  var lang = "en";
  var state = null;
  var host = "";
  var qrVersion = 0;
  var $ = function (id) { return document.getElementById(id); };

  function t(key, vars) {
    var s = (T[lang] && T[lang][key]) || T.en[key] || key;
    if (vars) Object.keys(vars).forEach(function (k) { s = s.split("{" + k + "}").join(vars[k]); });
    return s;
  }
  function applyLang() {
    document.documentElement.lang = lang;
    document.querySelectorAll("[data-t]").forEach(function (el) { el.textContent = t(el.getAttribute("data-t")); });
    $("lang-en").classList.toggle("on", lang === "en");
    $("lang-bn").classList.toggle("on", lang === "bn");
    if (state) render();
  }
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
    if (b >= 1e12) return (b / 1e12).toFixed(1) + " TB";
    if (b >= 1e9) return (b / 1e9).toFixed(1) + " GB";
    return Math.round(b / 1e6) + " MB";
  }
  function ago(ms) {
    var m = Math.floor((Date.now() - ms) / 60000);
    if (m < 2) return t("justNow");
    if (m < 60) return t("minutesAgo", { n: m });
    if (m < 60 * 48) return t("hoursAgo", { n: Math.floor(m / 60) });
    return t("daysAgo", { n: Math.floor(m / 1440) });
  }
  function setQR() {
    $("qr").src = "/admin/qr.png?t=" + encodeURIComponent(token) + "&host=" + encodeURIComponent(host) + "&v=" + qrVersion;
  }
  function render() {
    var s = state;
    var addrs = s.addresses || [];
    $("no-net").hidden = addrs.length > 0;
    $("qr").hidden = addrs.length === 0;
    if (addrs.length && addrs.indexOf(host) < 0) { host = addrs[0]; setQR(); }
    $("address").textContent = host ? host : "—";
    $("addr-other-wrap").hidden = addrs.length < 2;
    var sel = $("addr-select");
    if (sel.options.length !== addrs.length) {
      sel.innerHTML = "";
      addrs.forEach(function (a) { var o = document.createElement("option"); o.value = a; o.textContent = a; sel.appendChild(o); });
    }
    sel.value = host;

    $("count").textContent = s.files.toLocaleString();
    $("size").textContent = size(s.bytes);
    var low = s.freeBytes > 0 && s.freeBytes < 2e9;
    $("free").textContent = s.freeBytes ? t(low ? "lowSpace" : "free", { size: size(s.freeBytes) }) : "";
    $("free").classList.toggle("warn", low);
    $("folder").textContent = s.backupDir;
    $("autostart").checked = s.autostart;
    $("allow-browser").checked = s.allowBrowser;

    var up = (s.uploads || []).filter(function (u) { return u.offset > 0 && u.offset < u.size; });
    var phonesById = {};
    s.phones.forEach(function (p) { phonesById[p.id] = p.name; });
    if (up.length) {
      var u = up[0];
      $("status-line").textContent = t("receiving", { name: u.name, phone: phonesById[u.device] || "" });
      $("progress-wrap").hidden = false;
      $("progress").style.width = Math.round(100 * u.offset / Math.max(1, u.size)) + "%";
    } else {
      $("progress-wrap").hidden = true;
      $("status-line").textContent = s.phones.length && s.files ? t("allSafe") : t("waiting");
    }

    $("no-phones").hidden = s.phones.length > 0;
    var ul = $("phones");
    ul.innerHTML = "";
    s.phones.forEach(function (p) {
      var li = document.createElement("li");
      var info = document.createElement("div");
      var name = document.createElement("strong");
      name.textContent = p.name + (p.platform === "browser" ? " (" + t("browser") + ")" : "");
      var sub = document.createElement("span");
      sub.className = "muted small";
      sub.textContent = t("files", { n: p.files }) + " · " + t("lastSeen", { when: ago(p.lastSeen) });
      info.appendChild(name); info.appendChild(document.createElement("br")); info.appendChild(sub);
      var btn = document.createElement("button");
      btn.className = "btn small-btn";
      btn.type = "button";
      btn.textContent = t("remove");
      btn.onclick = function () {
        if (confirm(t("removeConfirm", { phone: p.name }))) api("/admin/remove-phone", { id: p.id }).then(refresh);
      };
      li.appendChild(info); li.appendChild(btn);
      ul.appendChild(li);
    });
  }
  var failures = 0;
  function refresh() {
    return api("/admin/state").then(function (s) {
      failures = 0;
      var first = !state;
      state = s;
      if (first) { lang = s.language || "en"; applyLang(); }
      render();
    }).catch(function () {
      failures++;
      if (failures === 3) $("status-line").textContent = t("lostConnection");
    });
  }

  $("lang-en").onclick = function () { lang = "en"; applyLang(); api("/admin/settings", { language: "en" }); };
  $("lang-bn").onclick = function () { lang = "bn"; applyLang(); api("/admin/settings", { language: "bn" }); };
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

  applyLang();
  refresh().then(function () { if (!$("qr").src) setQR(); });
  setInterval(function () { if (!document.hidden) refresh(); }, 2000);
})();
