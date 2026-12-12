// Sippy site: remembers the chosen language, offers Chinese on the English
// page when the browser prefers it, and pours the glasses once. No tracking.
(function () {
  "use strict";
  var KEY = "sippy-lang";

  function save(lang) {
    try { localStorage.setItem(KEY, lang); } catch (e) { /* private mode */ }
  }
  function load() {
    try { return localStorage.getItem(KEY); } catch (e) { return null; }
  }

  // Any link that switches language records the choice.
  var switches = document.querySelectorAll("[data-set-lang]");
  for (var i = 0; i < switches.length; i++) {
    switches[i].addEventListener("click", function (ev) {
      save(ev.currentTarget.getAttribute("data-set-lang"));
    });
  }

  // English page only: offer, never force, the Chinese page.
  var offer = document.getElementById("zh-offer");
  if (offer && !load()) {
    var langs = navigator.languages && navigator.languages.length
      ? navigator.languages
      : [navigator.language || ""];
    if (/^zh\b/i.test(langs[0] || "")) {
      offer.hidden = false;
      var stay = offer.querySelector("[data-dismiss]");
      if (stay) {
        stay.addEventListener("click", function () {
          save("en");
          offer.hidden = true;
        });
      }
    }
  }

  // Fill the glasses once when they scroll into view.
  var glasses = document.querySelector(".glasses");
  var reduce = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  if (glasses && !reduce && "IntersectionObserver" in window) {
    var r = glasses.getBoundingClientRect();
    if (r.top > window.innerHeight) {
      document.documentElement.classList.add("js-motion");
      var io = new IntersectionObserver(function (entries) {
        if (entries[0].isIntersecting) {
          // next frame so the empty state is painted first
          requestAnimationFrame(function () { glasses.classList.add("poured"); });
          io.disconnect();
        }
      }, { threshold: 0.35 });
      io.observe(glasses);
    }
  }
})();
