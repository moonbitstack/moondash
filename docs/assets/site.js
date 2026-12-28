(function () {
  "use strict";
  var root = document.documentElement;
  var media = window.matchMedia ? window.matchMedia("(prefers-color-scheme: dark)") : null;
  var manual = false;

  function systemTheme() {
    return media && media.matches ? "dark" : "light";
  }

  function updateThemeUI() {
    var current = root.dataset.theme;
    document.querySelectorAll("[data-theme-set]").forEach(function (btn) {
      btn.setAttribute("aria-pressed", String(btn.dataset.themeSet === current));
    });
    document.querySelectorAll("[data-edition-label]").forEach(function (el) {
      el.textContent = current === "dark" ? "Executive binder" : "Driver workbook";
    });
  }

  function initTheme() {
    updateThemeUI();
    document.querySelectorAll("[data-theme-set]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        manual = true;
        root.dataset.theme = btn.dataset.themeSet === "dark" ? "dark" : "light";
        updateThemeUI();
      });
    });
    if (media) {
      var follow = function () {
        if (manual) return;
        root.dataset.theme = systemTheme();
        updateThemeUI();
      };
      if (media.addEventListener) media.addEventListener("change", follow);
      else if (media.addListener) media.addListener(follow);
    }
  }

  function initGuards() {
    document.addEventListener("dragstart", function (e) {
      var target = e.target && e.target.closest ? e.target.closest("img,svg,canvas,a") : null;
      if (target) e.preventDefault();
    });
    document.addEventListener("keydown", function (e) {
      if (!(e.ctrlKey || e.metaKey) || e.altKey) return;
      if (e.key.toLowerCase() !== "a") return;
      var active = document.activeElement;
      if (active && (active.tagName === "INPUT" || active.tagName === "TEXTAREA" || active.isContentEditable)) return;
      e.preventDefault();
      var sel = window.getSelection();
      var container = null;
      if (sel && sel.anchorNode) {
        var node = sel.anchorNode.nodeType === 1 ? sel.anchorNode : sel.anchorNode.parentElement;
        if (node && node.closest) container = node.closest("pre, code");
      }
      if (!container && active && active.closest) container = active.closest("pre, code");
      if (container && sel) {
        var range = document.createRange();
        var pre = container.closest("pre") || container;
        range.selectNodeContents(pre);
        sel.removeAllRanges();
        sel.addRange(range);
      }
    });
  }

  function initRail() {
    var rail = document.createElement("div");
    rail.className = "scope-rail";
    rail.setAttribute("aria-hidden", "true");
    var thumb = document.createElement("div");
    thumb.className = "scope-thumb";
    rail.appendChild(thumb);
    document.body.appendChild(rail);
    var idleTimer = null;
    var dragging = false;
    var dragStartY = 0;
    var dragStartScroll = 0;

    function metrics() {
      var vh = window.innerHeight;
      var sh = Math.max(document.documentElement.scrollHeight, document.body.scrollHeight);
      var thumbHeight = Math.max(36, vh * vh / Math.max(sh, vh));
      return { vh: vh, sh: sh, thumbHeight: thumbHeight };
    }
    function update() {
      var m = metrics();
      if (m.sh <= m.vh + 2) {
        rail.style.display = "none";
        return;
      }
      rail.style.display = "";
      thumb.style.height = m.thumbHeight + "px";
      var maxScroll = m.sh - m.vh;
      var maxY = m.vh - m.thumbHeight;
      var y = maxScroll > 0 ? (window.scrollY / maxScroll) * maxY : 0;
      y = Math.max(0, Math.min(maxY, y));
      thumb.style.transform = "translateY(" + y + "px)";
      rail.classList.remove("is-idle");
      clearTimeout(idleTimer);
      idleTimer = setTimeout(function () { rail.classList.add("is-idle"); }, 1600);
    }
    thumb.addEventListener("pointerdown", function (e) {
      e.preventDefault();
      dragging = true;
      dragStartY = e.clientY;
      dragStartScroll = window.scrollY;
      thumb.setPointerCapture(e.pointerId);
      thumb.classList.add("dragging");
    });
    thumb.addEventListener("pointermove", function (e) {
      if (!dragging) return;
      var m = metrics();
      var maxY = m.vh - m.thumbHeight;
      var maxScroll = m.sh - m.vh;
      if (maxY <= 0) return;
      var delta = ((e.clientY - dragStartY) / maxY) * maxScroll;
      window.scrollTo(0, Math.max(0, Math.min(maxScroll, dragStartScroll + delta)));
    });
    function endDrag(e) {
      if (!dragging) return;
      dragging = false;
      thumb.classList.remove("dragging");
      try { thumb.releasePointerCapture(e.pointerId); } catch (err) {}
    }
    thumb.addEventListener("pointerup", endDrag);
    thumb.addEventListener("pointercancel", endDrag);
    window.addEventListener("scroll", update, { passive: true });
    window.addEventListener("resize", update, { passive: true });
    window.addEventListener("load", update);
    if (window.ResizeObserver) {
      try { new ResizeObserver(update).observe(document.body); } catch (e) {}
    }
    update();
  }

  function initApiFilter() {
    var input = document.querySelector("[data-api-filter]");
    if (!input) return;
    var entries = Array.prototype.slice.call(document.querySelectorAll("[data-api-entry]"));
    var empty = document.querySelector("[data-api-empty]");
    var showEl = document.querySelector("[data-api-showing]");
    var total = entries.length;
    function render() {
      var q = input.value.trim().toLowerCase();
      var shown = 0;
      entries.forEach(function (entry) {
        var matches = !q || entry.textContent.toLowerCase().indexOf(q) >= 0;
        entry.hidden = !matches;
        if (matches) shown++;
      });
      if (empty) empty.classList.toggle("show", shown === 0);
      if (showEl) showEl.textContent = "Showing " + shown + " / " + total + " entries";
    }
    input.addEventListener("input", render);
    render();
  }

  initTheme();
  initGuards();
  initRail();
  initApiFilter();
})();
