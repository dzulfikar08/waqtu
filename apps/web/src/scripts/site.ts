/**
 * JoyoSukmo site interactivity — vanilla TS, zero framework.
 * Wires up: header scroll state, mobile menu, FAQ accordion, media lightbox,
 * download links, and One Dollar Stats scroll-depth events.
 * Analytics clicks fire automatically via the `data-s-event` attributes.
 */

const DOWNLOAD_URL =
  import.meta.env.PUBLIC_DOWNLOAD_URL || "https://waqt-updates.dzulfikar-at.workers.dev/latest";

type Stonks = { event: (name: string, properties?: Record<string, unknown>) => void };
const stonks = (): Stonks | undefined => (window as unknown as { Stonks?: Stonks }).Stonks;

// ---------- header scroll state ----------
function initHeader() {
  const header = document.getElementById("site-header");
  if (!header) return;
  const onScroll = () => {
    header.dataset.scrolled = window.scrollY > 10 ? "true" : "false";
  };
  onScroll();
  window.addEventListener("scroll", onScroll, { passive: true });
}

// ---------- mobile menu ----------
function initMobileMenu() {
  const toggle = document.getElementById("menu-toggle");
  const overlay = document.getElementById("mobile-menu");
  const links = document.querySelectorAll<HTMLElement>("#mobile-menu a[data-nav]");
  if (!toggle || !overlay) return;

  const setOpen = (open: boolean) => {
    overlay.dataset.open = open ? "true" : "false";
    toggle.dataset.open = open ? "true" : "false";
    toggle.setAttribute("aria-expanded", String(open));
    document.body.style.overflow = open ? "hidden" : "";
  };

  toggle.addEventListener("click", () => setOpen(overlay.dataset.open !== "true"));
  overlay.addEventListener("click", (e) => {
    if (e.target === overlay) setOpen(false);
  });
  links.forEach((a) => a.addEventListener("click", () => setOpen(false)));
}

// ---------- FAQ accordion ----------
function initFaq() {
  const items = document.querySelectorAll<HTMLElement>(".faq-item");
  items.forEach((item) => {
    const btn = item.querySelector<HTMLButtonElement>(".faq-question");
    if (!btn) return;
    btn.addEventListener("click", () => {
      const wasOpen = item.classList.contains("open");
      items.forEach((i) => {
        i.classList.remove("open");
        i.querySelector(".faq-question")?.setAttribute("aria-expanded", "false");
      });
      if (!wasOpen) {
        item.classList.add("open");
        btn.setAttribute("aria-expanded", "true");
      }
    });
  });
}

// ---------- media lightbox ----------
function initLightbox() {
  const triggers = document.querySelectorAll<HTMLElement>("[data-media]");
  const viewer = document.getElementById("media-viewer");
  if (!triggers.length || !viewer) return;
  const slot = viewer.querySelector<HTMLElement>("[data-viewer-content]");
  const close = () => {
    viewer.dataset.open = "false";
    if (slot) slot.innerHTML = "";
    document.body.style.overflow = "";
  };

  triggers.forEach((el) => {
    el.addEventListener("click", () => {
      const media = el.dataset.media;
      if (!media || !slot) return;
      if (media === "video2") {
        slot.innerHTML = `<video autoplay loop muted playsInline class="w-full rounded-lg shadow-2xl"><source src="/waqtu-3.mp4" type="video/mp4" /></video>`;
      } else if (media === "menuBar") {
        slot.innerHTML = `<img src="/waqtu-4.webp" alt="JoyoSukmo menu bar showing prayer time countdown" class="w-full rounded-lg shadow-2xl" />`;
      } else {
        slot.innerHTML = `<img src="/waqtu.webp" alt="Teams calendar showing prayer time blocked as busy" class="w-full rounded-lg shadow-2xl" />`;
      }
      viewer.dataset.open = "true";
      document.body.style.overflow = "hidden";
    });
  });

  viewer.addEventListener("click", (e) => {
    if (e.target === viewer) close();
  });
  document.getElementById("media-viewer-close")?.addEventListener("click", close);
  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape") close();
  });
}

// ---------- scroll-depth analytics ----------
function initScrollDepth() {
  const milestones = [25, 50, 75, 100];
  const hit = new Set<number>();
  const onScroll = () => {
    const max = document.body.scrollHeight - window.innerHeight;
    const pct = max > 0 ? (window.scrollY / max) * 100 : 100;
    milestones.forEach((m) => {
      if (pct >= m && !hit.has(m)) {
        hit.add(m);
        stonks()?.event("scroll_depth", { percent: m });
      }
    });
  };
  window.addEventListener("scroll", onScroll, { passive: true });
}

// ---------- set dynamic download hrefs ----------
function initDownloadLinks() {
  document.querySelectorAll<HTMLAnchorElement>("[data-download-url]").forEach((a) => {
    a.href = DOWNLOAD_URL;
  });
}

function init() {
  initHeader();
  initMobileMenu();
  initFaq();
  initLightbox();
  initScrollDepth();
  initDownloadLinks();
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", init);
} else {
  init();
}
