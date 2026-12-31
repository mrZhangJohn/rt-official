/* RedThunder · 配色色卡与详情页图库
 * 零依赖。色卡用 role=radio + aria-checked，支持方向键。
 * 约定：
 *   <div class="swatch-group" data-target-img="#id">  ← 要切换的 <img> 选择器（可省）
 *   <button class="swatch" role="radio" aria-checked data-img data-imgset
 *           data-name-en data-name-zh style="--sw:#15161a">
 * 当前配色名显示在同级或父级的 .swatch-name 上。
 */
(function () {
  'use strict';

  var lang = (document.documentElement.lang || 'en').toLowerCase();
  var isZh = lang.indexOf('zh') === 0;

  function colorName(btn) {
    var v = btn.getAttribute(isZh ? 'data-name-zh' : 'data-name-en');
    return v || btn.getAttribute('title') || '';
  }

  /* 主图切换：短暂压低透明度 → 换源 → 恢复。恢复有兜底定时器，避免 load 未触发时卡在半透明 */
  function swapImage(img, btn) {
    var src = btn.getAttribute('data-img');
    if (!img || !src || img.getAttribute('src') === src) return;
    var srcset = btn.getAttribute('data-imgset');
    img.classList.add('is-swapping');
    var finished = false;
    var done = function () {
      if (finished) return;
      finished = true;
      img.classList.remove('is-swapping');
    };
    var apply = function () {
      img.setAttribute('src', src);
      if (srcset) { img.setAttribute('srcset', srcset); } else { img.removeAttribute('srcset'); }
      if (img.complete) { done(); } else { img.addEventListener('load', done, { once: true }); }
      window.setTimeout(done, 700);
    };
    if (window.requestAnimationFrame) { window.setTimeout(apply, 110); } else { apply(); }
  }

  function initGroup(group) {
    var swatches = Array.prototype.slice.call(group.querySelectorAll('.swatch'));
    if (!swatches.length) { return; }

    var scope = group.parentNode || document;
    var nameEl = scope.querySelector('.swatch-name') || document.querySelector(
      '[data-swatch-name-for="' + (group.id || '') + '"]');
    var targetSel = group.getAttribute('data-target-img');
    var img = null;
    if (targetSel) {
      try { img = document.querySelector(targetSel); } catch (e) { img = null; }
    }

    function select(btn, focus) {
      swatches.forEach(function (b) {
        b.setAttribute('aria-checked', b === btn ? 'true' : 'false');
        b.setAttribute('tabindex', b === btn ? '0' : '-1');
      });
      if (nameEl) { nameEl.textContent = colorName(btn); }
      if (img) { swapImage(img, btn); }
      if (focus) { btn.focus(); }
      var ev = null;
      try { ev = new CustomEvent('swatchchange', { detail: { color: btn.getAttribute('data-color') || '' } }); } catch (e2) { ev = null; }
      if (ev) { group.dispatchEvent(ev); }
    }

    group.setAttribute('role', group.getAttribute('role') || 'radiogroup');
    swatches.forEach(function (btn) {
      btn.addEventListener('click', function () { select(btn); });
    });

    group.addEventListener('keydown', function (e) {
      var i = swatches.indexOf(document.activeElement);
      if (i < 0) { return; }
      var n = -1;
      if (e.key === 'ArrowRight' || e.key === 'ArrowDown') { n = (i + 1) % swatches.length; }
      else if (e.key === 'ArrowLeft' || e.key === 'ArrowUp') { n = (i - 1 + swatches.length) % swatches.length; }
      else if (e.key === 'Home') { n = 0; }
      else if (e.key === 'End') { n = swatches.length - 1; }
      if (n < 0) { return; }
      e.preventDefault();
      select(swatches[n], true);
    });

    /* 初始状态：优先 aria-checked=true，否则第一个 */
    var initial = group.querySelector('.swatch[aria-checked="true"]') || swatches[0];
    select(initial);
  }

  /* 详情页缩略图条 */
  function initThumbs() {
    var bars = document.querySelectorAll('.pdp-thumbs');
    Array.prototype.forEach.call(bars, function (bar) {
      var btns = Array.prototype.slice.call(bar.querySelectorAll('button'));
      var sel = bar.getAttribute('data-target-img');
      var img = null;
      if (sel) { try { img = document.querySelector(sel); } catch (e) { img = null; } }
      btns.forEach(function (btn) {
        btn.addEventListener('click', function () {
          btns.forEach(function (b) { b.setAttribute('aria-current', b === btn ? 'true' : 'false'); });
          swapImage(img, btn);
        });
      });
    });
  }

  function init() {
    Array.prototype.forEach.call(document.querySelectorAll('.swatch-group'), initGroup);
    initThumbs();
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
