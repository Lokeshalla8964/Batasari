// Batasari website: header shadow on scroll, the mobile menu, the
// reveal-on-scroll motion and the contact form. Everything here is an
// enhancement - every page reads fine without it.
(function () {
  document.documentElement.classList.remove("no-js");

  // Header gains a border once the page scrolls.
  var header = document.querySelector(".site-header");
  function onScroll() {
    if (header) header.classList.toggle("scrolled", window.scrollY > 8);
  }
  window.addEventListener("scroll", onScroll, { passive: true });
  onScroll();

  // Mobile menu.
  var toggle = document.querySelector(".menu-toggle");
  var menu = document.getElementById("mobile-menu");
  if (toggle && menu) {
    toggle.addEventListener("click", function () {
      var open = menu.classList.toggle("open");
      toggle.setAttribute("aria-expanded", open ? "true" : "false");
    });
    menu.addEventListener("click", function (e) {
      if (e.target.closest("a")) {
        menu.classList.remove("open");
        toggle.setAttribute("aria-expanded", "false");
      }
    });
    document.addEventListener("keydown", function (e) {
      if (e.key === "Escape" && menu.classList.contains("open")) {
        menu.classList.remove("open");
        toggle.setAttribute("aria-expanded", "false");
        toggle.focus();
      }
    });
  }

  // Reveal on scroll.
  var items = document.querySelectorAll(".reveal");
  if ("IntersectionObserver" in window) {
    var io = new IntersectionObserver(
      function (entries) {
        entries.forEach(function (entry) {
          if (entry.isIntersecting) {
            entry.target.classList.add("in");
            io.unobserve(entry.target);
          }
        });
      },
      { rootMargin: "0px 0px -8% 0px", threshold: 0.08 }
    );
    items.forEach(function (el) { io.observe(el); });
  } else {
    items.forEach(function (el) { el.classList.add("in"); });
  }

  // Contact form -> backend /api/contact (see backend/contact.js).
  var form = document.getElementById("contact-form");
  if (form) {
    var status = document.getElementById("form-status");
    var button = form.querySelector("button[type=submit]");

    form.addEventListener("submit", function (e) {
      e.preventDefault();
      status.className = "form-status";
      status.textContent = "";

      var data = {
        name: form.name.value,
        email: form.email.value,
        topic: form.topic.value,
        message: form.message.value,
        website: form.website.value,
      };

      button.disabled = true;
      button.textContent = "Sending…";

      fetch("https://backend-nine-eta-47.vercel.app/api/contact", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(data),
      })
        .then(function (r) { return r.json().catch(function () { return {}; }); })
        .then(function (res) {
          if (res && res.success) {
            form.reset();
            status.className = "form-status ok";
            status.textContent = "Thanks - your message is with our team. We reply by email within 1–2 business days.";
          } else {
            status.className = "form-status err";
            status.textContent = (res && res.message) || "Something went wrong. Please email support@batasariapp.com.";
          }
        })
        .catch(function () {
          status.className = "form-status err";
          status.textContent = "Couldn't reach us - check your connection, or email support@batasariapp.com.";
        })
        .finally(function () {
          button.disabled = false;
          button.textContent = "Send message";
          status.focus();
        });
    });
  }
})();
