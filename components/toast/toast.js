// <ui-toast> — a toast host.
//
// Drop a single host element on the page (usually once, near the end
// of <body>):
//
//   <ui-toast></ui-toast>
//
// Then grab it and call show():
//
//   const toaster = document.querySelector("ui-toast");
//   toaster.show("Saved!", { duration: 3000, variant: "success" });
//
// Each show() appends a self-dismissing toast to a stack rendered in
// the host's shadow root. Variants: "default" | "success" | "error".
//
// No dependencies, no build step.

if (!customElements.get("ui-toast")) {
  class UiToast extends HTMLElement {
    constructor() {
      super();
      const root = this.attachShadow({ mode: "open" });
      root.innerHTML = `
        <style>
          :host {
            position: fixed;
            bottom: 1rem;
            right: 1rem;
            z-index: 9999;
            display: flex;
            flex-direction: column;
            gap: 0.5rem;
            pointer-events: none;
            font: inherit;
          }
          .toast {
            pointer-events: auto;
            min-width: 12rem;
            max-width: 22rem;
            padding: 0.75rem 1rem;
            border-radius: 0.5rem;
            background: #1f2937;
            color: #f9fafb;
            box-shadow: 0 8px 24px rgba(0, 0, 0, 0.25);
            font-size: 0.9rem;
            line-height: 1.35;
            opacity: 0;
            transform: translateY(0.5rem);
            transition: opacity 160ms ease, transform 160ms ease;
          }
          .toast.show {
            opacity: 1;
            transform: translateY(0);
          }
          .toast.success { background: #166534; }
          .toast.error { background: #991b1b; }
        </style>
      `;
      this._root = root;
    }

    // show(message, { duration = 3000, variant = "default" })
    show(message, options) {
      const opts = options || {};
      const duration = typeof opts.duration === "number" ? opts.duration : 3000;
      const variant = opts.variant || "default";

      const el = document.createElement("div");
      el.className = "toast";
      if (variant && variant !== "default") el.classList.add(variant);
      el.setAttribute("role", variant === "error" ? "alert" : "status");
      el.setAttribute(
        "aria-live",
        variant === "error" ? "assertive" : "polite",
      );
      el.textContent = message == null ? "" : String(message);
      this._root.appendChild(el);

      // Force a reflow so the entrance transition runs.
      void el.offsetWidth;
      el.classList.add("show");

      const dismiss = () => {
        el.classList.remove("show");
        const cleanup = () => el.remove();
        el.addEventListener("transitionend", cleanup, { once: true });
        // Fallback in case transitionend never fires.
        setTimeout(cleanup, 300);
      };

      if (duration > 0) setTimeout(dismiss, duration);

      // Return a handle so callers can dismiss early.
      return { dismiss, element: el };
    }
  }

  customElements.define("ui-toast", UiToast);
}
