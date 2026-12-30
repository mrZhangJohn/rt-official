/* =========================================================
   i18n 运行时（无依赖）
   - 文案源：/assets/strings.js（构建时由 src/data/strings.json 生成）
   - 加语种：只在 strings.json 里加一个语言节点，页面不动
   - 支持：文本节点、占位符、alt、aria-label、title 属性、单页 <title>
   - 调试：await window.rt.setLang('en') 可强制切换（截图/自测用）
   ========================================================= */
(function () {
  var DICT = window.STRINGS || {};
  var FALLBACK = 'en';
  var KEY = 'rt.lang';
  var ORDER = ['en', 'zh-CN'];   // 加语种：在 strings.json 里加节点，再把语言代码追加到这里
  var ATTRS = { placeholder: 'placeholder', alt: 'alt', aria: 'aria-label', title: 'title' };

  function dictFor(lang) {
    var d = DICT[lang] || {};
    var base = DICT[FALLBACK] || {};
    // 缺词条时回落到默认语种，避免出现空白
    return { get: function (k) { return d[k] != null ? d[k] : base[k]; } };
  }

  function pick() {
    // 1) URL 显式指定：?lang=en 方便分享与自测
    try {
      var q = new URLSearchParams(location.search).get('lang');
      if (q && DICT[q]) { localStorage.setItem(KEY, q); return q; }
    } catch (e) {}
    var saved = null;
    try { saved = localStorage.getItem(KEY); } catch (e) {}
    if (saved && DICT[saved]) return saved;
    var nav = String(navigator.language || 'en').toLowerCase();
    return nav.indexOf('zh') === 0 && DICT['zh-CN'] ? 'zh-CN' : FALLBACK;
  }

  function isPlainText(el) {
    // 只替换纯文本节点，避免覆盖 <b>/<span> 这类内联结构
    for (var i = 0; i < el.childNodes.length; i++) {
      if (el.childNodes[i].nodeType === 1) return false;
    }
    return true;
  }

  function apply(lang) {
    var d = dictFor(lang);

    document.querySelectorAll('[data-i18n]').forEach(function (el) {
      if (!isPlainText(el)) return;
      var v = d.get(el.getAttribute('data-i18n'));
      if (v != null) el.textContent = v;
    });

    document.querySelectorAll('[data-i18n-html]').forEach(function (el) {
      var v = d.get(el.getAttribute('data-i18n-html'));
      if (v != null) el.innerHTML = v;   // 仅用于含 <b>/<br> 的短句，词典由本站控制
    });

    Object.keys(ATTRS).forEach(function (slot) {
      var sel = '[data-i18n-' + slot + ']';
      document.querySelectorAll(sel).forEach(function (el) {
        var v = d.get(el.getAttribute('data-i18n-' + slot));
        if (v != null) el.setAttribute(ATTRS[slot], v);
      });
    });

    var tkey = document.documentElement.getAttribute('data-title-key');
    var tval = tkey ? d.get(tkey) : null;
    if (tval) document.title = tval;

    document.documentElement.lang = lang;
    document.documentElement.setAttribute('data-lang', lang);
    var btn = document.getElementById('langBtn');
    if (btn) btn.textContent = lang === 'en' ? 'EN / 中文' : '中文 / EN';
    document.dispatchEvent(new CustomEvent('rt:lang', { detail: { lang: lang } }));
  }

  var lang = pick();
  apply(lang);

  var btn = document.getElementById('langBtn');
  if (btn) {
    btn.addEventListener('click', function () {
      var langs = ORDER.filter(function (l) { return !!DICT[l]; });
      var i = langs.indexOf(lang);
      lang = langs[(i + 1) % langs.length] || FALLBACK;
      try { localStorage.setItem(KEY, lang); } catch (e) {}
      apply(lang);
    });
  }

  var toggle = document.querySelector('.nav-toggle');
  var nav = document.getElementById('siteNav');
  if (toggle && nav) {
    toggle.addEventListener('click', function () {
      var open = nav.classList.toggle('open');
      toggle.setAttribute('aria-expanded', String(open));
    });
  }

  window.rt = {
    get lang() { return lang; },
    setLang: function (l) {
      if (!DICT[l]) return false;
      lang = l;
      try { localStorage.setItem(KEY, l); } catch (e) {}
      apply(l);
      return true;
    },
    langs: Object.keys(DICT)
  };

  /* 自检浮层：?selftest=1 —— 验收时一眼看清语言、标题、缺词条，上线前删掉也不影响 */
  if (/[?&]selftest=1/.test(location.search)) {
    var d = dictFor(lang);
    var total = document.querySelectorAll('[data-i18n],[data-i18n-html]').length;
    var missing = [];
    document.querySelectorAll('[data-i18n]').forEach(function (el) {
      var k = el.getAttribute('data-i18n');
      if (d.get(k) == null) missing.push(k);
    });
    var box = document.createElement('pre');
    box.style.cssText = 'position:fixed;left:12px;bottom:12px;z-index:9999;max-width:90vw;margin:0;padding:12px 14px;' +
      'background:#0a0a0ce6;border:1px solid #ff2d2d;border-radius:8px;color:#eee;font:12px/1.6 ui-monospace,monospace;white-space:pre-wrap';
    box.textContent = 'SELFTEST\nlang    = ' + lang +
      '\ntitle   = ' + document.title +
      '\ni18n 节点 = ' + total +
      '\n缺词条   = ' + (missing.length ? missing.slice(0, 8).join(', ') : 'none');
    document.body.appendChild(box);
  }
})();
