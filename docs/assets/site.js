(function () {
  "use strict";
  var root = document.documentElement;
  var media = window.matchMedia ? window.matchMedia("(prefers-color-scheme: dark)") : null;
  var manual = root.dataset.themeSource === "manual";

  function systemTheme() {
    return media && media.matches ? "dark" : "light";
  }

  function storeChoice(theme) {
    try {
      if (theme) window.sessionStorage.setItem("md-theme", theme);
      else window.sessionStorage.removeItem("md-theme");
    } catch (err) {}
  }

  function syncFavicon() {
    var link = document.querySelector('link[rel="icon"]');
    if (!link || !link.dataset.iconNight) return;
    if (!link.dataset.iconDay) link.dataset.iconDay = link.getAttribute("href") || "";
    var theme = root.dataset.theme;
    if (theme !== "dark" && theme !== "light") theme = systemTheme();
    link.setAttribute("href", theme === "dark" ? link.dataset.iconNight : link.dataset.iconDay);
  }

  function updateThemeUI() {
    var current = root.dataset.theme;
    document.querySelectorAll("[data-theme-set]").forEach(function (btn) {
      btn.setAttribute("aria-pressed", String(btn.dataset.themeSet === current));
    });
    document.querySelectorAll("[data-edition-label]").forEach(function (el) {
      el.textContent = current === "dark" ? "Executive binder" : "Driver workbook";
    });
    syncFavicon();
  }

  function initTheme() {
    updateThemeUI();
    document.querySelectorAll("[data-theme-set]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        manual = true;
        var next = btn.dataset.themeSet === "dark" ? "dark" : "light";
        root.dataset.theme = next;
        root.dataset.themeSource = "manual";
        storeChoice(next);
        updateThemeUI();
      });
    });
    if (media) {
      var follow = function () {
        if (manual) return;
        root.dataset.theme = systemTheme();
        root.dataset.themeSource = "system";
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
      document.querySelectorAll(".api-pkg").forEach(function (pkg) {
        var visible = pkg.querySelectorAll("[data-api-entry]:not([hidden])").length;
        pkg.hidden = visible === 0;
      });
      document.querySelectorAll(".api-jump a").forEach(function (link) {
        var target = document.getElementById((link.getAttribute("href") || "").slice(1));
        link.classList.toggle("is-dim", Boolean(target && target.hidden));
      });
      if (empty) empty.classList.toggle("show", shown === 0);
      if (showEl) showEl.textContent = "Showing " + shown + " / " + total + " entries";
    }
    input.addEventListener("input", render);
    render();
  }

  function initGuideNav() {
    var links = Array.prototype.slice.call(document.querySelectorAll(".channel-nav a[href^='#']"));
    if (!links.length || !window.IntersectionObserver) return;
    var byId = {};
    links.forEach(function (link) {
      byId[link.getAttribute("href").slice(1)] = link;
    });
    var setActive = function (id) {
      links.forEach(function (link) {
        link.classList.toggle("on", link === byId[id]);
      });
    };
    var spy = new IntersectionObserver(function (entries) {
      var visible = entries
        .filter(function (entry) { return entry.isIntersecting; })
        .sort(function (a, b) { return a.boundingClientRect.top - b.boundingClientRect.top; });
      if (visible.length) setActive(visible[0].target.id);
    }, { rootMargin: "-12% 0px -68% 0px", threshold: 0 });
    Object.keys(byId).forEach(function (id) {
      var section = document.getElementById(id);
      if (section) spy.observe(section);
    });
    var first = document.querySelector(".guide-step[id]");
    if (first) setActive(first.id);
  }

  function initCodeHighlight() {
    var nodes = document.querySelectorAll("pre.code[data-lang='mbt'], pre.code[data-lang='moonbit']");
    if (!nodes.length) return;
    var pattern = /("(?:[^"\\]|\\.)*")|(\/\/[^\n]*)|(#[A-Za-z_][A-Za-z0-9_.]*)|(\b(?:test|fn|let|match|if|else|for|in|while|return|catch|raise|async|pub|priv|struct|enum|trait|impl|true|false|not|is)\b)|(@[a-z_][a-z0-9_]*)|(\b\d+(?:\.\d+)?\b)/g;
    nodes.forEach(function (pre) {
      if (pre.dataset.highlighted) return;
      var source = pre.textContent;
      var fragment = document.createDocumentFragment();
      var last = 0;
      var m;
      pattern.lastIndex = 0;
      while ((m = pattern.exec(source))) {
        if (m.index > last) fragment.appendChild(document.createTextNode(source.slice(last, m.index)));
        var span = document.createElement("span");
        if (m[1]) span.className = "tok-s";
        else if (m[2]) span.className = "tok-c";
        else if (m[3]) span.className = "tok-a";
        else if (m[4]) span.className = "tok-k";
        else if (m[5]) span.className = "tok-p";
        else span.className = "tok-n";
        span.textContent = m[0];
        fragment.appendChild(span);
        last = m.index + m[0].length;
      }
      if (last < source.length) fragment.appendChild(document.createTextNode(source.slice(last)));
      pre.textContent = "";
      pre.appendChild(fragment);
      pre.dataset.highlighted = "1";
    });
  }

  initTheme();
  initGuards();
  initRail();
  initApiFilter();
  initGuideNav();
  initCodeHighlight();
})();
