// <ui-modal> — an accessible dialog.
//
// Usage:
//
//   <ui-modal>
//     <span slot="title">Delete file?</span>
//     <p>This action cannot be undone.</p>
//   </ui-modal>
//
//   const modal = document.querySelector("ui-modal");
//   modal.open();   // or modal.close()
//
// Behaviour:
//   - role="dialog", aria-modal="true"
//   - opens/closes via open()/close() (also reflected by the `open` attr)
//   - closes on Escape and on backdrop click
//   - emits bubbling `open` and `close` events
//   - moves focus into the dialog on open and restores it on close
//
// Composition note: the close button is a <ui-icon-button>, referenced
// by TAG. That is why `modal` depends on `icon-button` in the registry —
// the dependency is resolved by the CLI copying icon-button.js in too,
// NOT by a JS import here (imports would break when files are copied
// into arbitrary locations).
//
// No build step.

if (!customElements.get("ui-modal")) {
  class UiModal extends HTMLElement {
    static get observedAttributes() {
      return ["open"];
    }

    constructor() {
      super();
      const root = this.attachShadow({ mode: "open" });
      root.innerHTML = `
        <style>
          :host { display: contents; }
          .backdrop {
            position: fixed;
            inset: 0;
            display: none;
            align-items: center;
            justify-content: center;
            padding: 1rem;
            background: rgba(0, 0, 0, 0.5);
            z-index: 1000;
          }
          :host([open]) .backdrop { display: flex; }
          .dialog {
            display: flex;
            flex-direction: column;
            gap: 0.75rem;
            width: min(32rem, 100%);
            max-height: 85vh;
            overflow: auto;
            padding: 1.25rem;
            border-radius: 0.75rem;
            background: #ffffff;
            color: #111827;
            box-shadow: 0 20px 60px rgba(0, 0, 0, 0.3);
            font: inherit;
          }
          .header {
            display: flex;
            align-items: flex-start;
            justify-content: space-between;
            gap: 0.75rem;
          }
          .title {
            margin: 0;
            font-size: 1.1rem;
            font-weight: 600;
          }
        </style>
        <div class="backdrop" part="backdrop">
          <div class="dialog" part="dialog" role="dialog" aria-modal="true" tabindex="-1">
            <div class="header">
              <h2 class="title" id="ui-modal-title"><slot name="title"></slot></h2>
              <ui-icon-button label="Close" class="close">✕</ui-icon-button>
            </div>
            <div class="body"><slot></slot></div>
          </div>
        </div>
      `;
      this._backdrop = root.querySelector(".backdrop");
      this._dialog = root.querySelector(".dialog");
      this._closeBtn = root.querySelector(".close");
      this._dialog.setAttribute("aria-labelledby", "ui-modal-title");
      this._lastFocused = null;
    }

    connectedCallback() {
      this._closeBtn.addEventListener("press", this._onClosePress);
      this._backdrop.addEventListener("mousedown", this._onBackdropDown);
      this.addEventListener("keydown", this._onKeydown);
    }

    disconnectedCallback() {
      this._closeBtn.removeEventListener("press", this._onClosePress);
      this._backdrop.removeEventListener("mousedown", this._onBackdropDown);
      this.removeEventListener("keydown", this._onKeydown);
    }

    attributeChangedCallback(name, oldValue, newValue) {
      if (name === "open" && oldValue !== newValue) {
        if (newValue !== null) this._afterOpen();
        else this._afterClose();
      }
    }

    get open() {
      return this.hasAttribute("open");
    }

    set open(value) {
      if (value) this.open_();
      else this.close();
    }

    // open() is the public verb; open_ avoids clashing with the getter.
    open() {
      this.open_();
    }

    open_() {
      if (this.hasAttribute("open")) return;
      this._lastFocused = document.activeElement;
      this.setAttribute("open", "");
    }

    close() {
      if (!this.hasAttribute("open")) return;
      this.removeAttribute("open");
    }

    _afterOpen() {
      // Focus the dialog so Escape + screen readers work immediately.
      this._dialog.focus();
      this.dispatchEvent(new CustomEvent("open", { bubbles: true }));
    }

    _afterClose() {
      const last = this._lastFocused;
      this._lastFocused = null;
      if (last && typeof last.focus === "function") last.focus();
      this.dispatchEvent(new CustomEvent("close", { bubbles: true }));
    }

    _onClosePress = () => {
      this.close();
    };

    _onBackdropDown = (event) => {
      // Only a click on the backdrop itself (not its contents) closes.
      if (event.target === this._backdrop) this.close();
    };

    _onKeydown = (event) => {
      if (event.key === "Escape" && this.hasAttribute("open")) {
        event.stopPropagation();
        this.close();
      }
    };
  }

  customElements.define("ui-modal", UiModal);
}
