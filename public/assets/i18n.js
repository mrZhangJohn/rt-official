/* =========================================================
   运行时脚本（无依赖）
   - 文案已在构建期写进 HTML，语种由 URL 路径决定（/ 为 en，/zh-CN/ 为中文）
   - 这里只保留：移动端导航折叠 + 自检浮层（?selftest=1）
   - 切换语言 = 点击 header 里的 <a class="lang-btn">，走真实 URL
   ========================================================= */
(function () {
  var lang = document.documentElement.getAttribute('lang') || 'en';

  var toggle = document.querySelector('.nav-toggle');
  var nav = document.getElementById('siteNav');
  if (toggle && nav) {
    toggle.addEventListener('click', function () {
      var open = nav.classList.toggle('open');
      toggle.setAttribute('aria-expanded', String(open));
    });
  }

  window.rt = { lang: lang };

  /* 自检浮层：?selftest=1 —— 一眼看清当前语种/路径/标题/未注入的节点 */
  if (/[?&]selftest=1/.test(location.search)) {
    var nodes = document.querySelectorAll('[data-i18n]');
    var empty = [];
    Array.prototype.forEach.call(nodes, function (el) {
      var txt = (el.textContent || '').trim();
      if (!txt || txt === el.getAttribute('data-i18n')) { empty.push(el.getAttribute('data-i18n')); }
    });

    var box = document.createElement('pre');
    box.style.cssText = 'position:fixed;left:12px;bottom:12px;z-index:9999;max-width:90vw;margin:0;padding:12px 14px;' +
      'background:#0a0a0ce6;border:1px solid #ff2d2d;border-radius:8px;color:#eee;font:12px/1.6 ui-monospace,monospace;white-space:pre-wrap';
    box.textContent = 'SELFTEST\nlang    = ' + lang +
      '\npath    = ' + location.pathname +
      '\ntitle   = ' + document.title +
      '\ni18n 节点 = ' + nodes.length +
      '\n未注入   = ' + (empty.length ? empty.slice(0, 8).join(', ') : 'none');
    document.body.appendChild(box);
  }
})();
