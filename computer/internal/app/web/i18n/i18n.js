// Shared translations for the phone page and the computer page.
// Text lives in /i18n/<code>.json; English is the fallback for anything missing.
(function () {
  "use strict";
  var en = {}, cur = {}, code = "en", list = [];

  function get(url) {
    return fetch(url, { cache: "no-store" }).then(function (r) {
      if (!r.ok) throw new Error(url);
      return r.json();
    });
  }

  // Picks the best language we have for a browser tag like "pt-BR" or "zh-Hant-TW".
  function match(tag) {
    if (!tag) return "";
    var t = String(tag).replace("_", "-").toLowerCase();
    var have = list.map(function (l) { return l.code.toLowerCase(); });
    if (have.indexOf(t) >= 0) return list[have.indexOf(t)].code;
    var base = t.split("-")[0];
    if (base === "zh") return /hant|tw|hk|mo/.test(t) ? "zh-TW" : "zh";
    if (base === "tl") base = "fil";
    if (base === "in") base = "id";
    return have.indexOf(base) >= 0 ? list[have.indexOf(base)].code : "";
  }

  function fromDevice() {
    var tags = navigator.languages && navigator.languages.length ? navigator.languages : [navigator.language];
    for (var i = 0; i < tags.length; i++) {
      var m = match(tags[i]);
      if (m) return m;
    }
    return "en";
  }

  function t(key, vars) {
    var s = cur[key] != null ? cur[key] : en[key] != null ? en[key] : key;
    if (vars) Object.keys(vars).forEach(function (k) { s = s.split("{" + k + "}").join(vars[k]); });
    return s;
  }

  function apply(root) {
    (root || document).querySelectorAll("[data-t]").forEach(function (el) {
      el.textContent = t(el.getAttribute("data-t"));
    });
    (root || document).querySelectorAll("[data-t-placeholder]").forEach(function (el) {
      el.placeholder = t(el.getAttribute("data-t-placeholder"));
    });
  }

  // choice: a language code, or "" to follow the device.
  function use(choice) {
    var want = match(choice) || fromDevice();
    var load = want === "en" ? Promise.resolve(en) : get("/i18n/" + want + ".json").catch(function () { want = "en"; return en; });
    return load.then(function (d) {
      cur = d;
      code = want;
      var info = list.filter(function (l) { return l.code === want; })[0] || {};
      document.documentElement.lang = want;
      document.documentElement.dir = info.rtl ? "rtl" : "ltr";
      apply();
      return want;
    });
  }

  // Fills a <select> with "Same as device" and every language, in its own name.
  function fillSelect(sel, choice) {
    sel.innerHTML = "";
    var o = document.createElement("option");
    o.value = "";
    o.textContent = t("systemDefault");
    sel.appendChild(o);
    list.forEach(function (l) {
      var op = document.createElement("option");
      op.value = l.code;
      op.textContent = l.name + (l.code === "en" ? "" : " · " + l.english);
      sel.appendChild(op);
    });
    sel.value = choice || "";
  }

  function number(n) {
    try { return Number(n).toLocaleString(code); } catch (e) { return String(n); }
  }

  window.KMPi18n = {
    ready: Promise.all([get("/i18n/en.json"), get("/i18n/languages.json")]).then(function (r) { en = r[0]; cur = en; list = r[1]; }),
    use: use, t: t, apply: apply, fillSelect: fillSelect, number: number,
    code: function () { return code; }
  };
})();
