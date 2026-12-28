(function () {
  var root = document.documentElement;
  var media = window.matchMedia ? window.matchMedia("(prefers-color-scheme: dark)") : null;
  function systemTheme() {
    return media && media.matches ? "dark" : "light";
  }
  var choice = null;
  try {
    choice = window.sessionStorage.getItem("md-theme");
  } catch (err) {
    choice = null;
  }
  if (choice !== "light" && choice !== "dark") choice = null;
  var navigation = null;
  try {
    navigation = performance.getEntriesByType("navigation")[0] || null;
  } catch (err) {
    navigation = null;
  }
  if (navigation && navigation.type === "reload") {
    choice = null;
    try {
      window.sessionStorage.removeItem("md-theme");
    } catch (err) {}
  }
  root.dataset.theme = choice || systemTheme();
  root.dataset.themeSource = choice ? "manual" : "system";
})();
