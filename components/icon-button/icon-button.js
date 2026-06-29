// <ui-icon-button> — an accessible icon button.
//
// Usage:
//   <ui-icon-button label="Close">✕</ui-icon-button>
//
// Renders a real <button> inside a shadow root, mirrors the `label`
// attribute onto aria-label, and emits a bubbling, composed `press`
// event when activated (click / Enter / Space, all handled natively
// by the inner button).
//
// No dependencies, no build step.

if (!customElements.get("ui-icon-button")) {
  class UiIconButton extends HTMLElement {
    static get observedAttributes() {
      return ["label", "disabled"];
    }

    constructor() {
      super();
      const root = this.attachShadow({ mode: "open" });
      root.innerHTML = `
        <style>
          :host {
            display: inline-flex;
          }
          button {
            display: inline-flex;
            align-items: center;
            justify-content: center;
            width: 2.25rem;
            height: 2.25rem;
            padding: 0;
            border: none;
            border-radius: 0.5rem;
            background: transparent;
            color: inherit;
            font: inherit;
            line-height: 1;
            cursor: pointer;
            transition: background-color 120ms ease, opacity 120ms ease;
          }
          button:hover {
            background: color-mix(in srgb, currentColor 12%, transparent);
          }
          button:active {
            background: color-mix(in srgb, currentColor 20%, transparent);
          }
          button:focus-visible {
            outline: 2px solid currentColor;
            outline-offset: 2px;
          }
          button:disabled {
            opacity: 0.45;
            cursor: not-allowed;
          }
          ::slotted(svg) {
            width: 1.25rem;
            height: 1.25rem;
          }
        </style>
        <button part="button" type="button">
          <slot></slot>
        </button>
      `;
      this._button = root.querySelector("button");
    }

    connectedCallback() {
      this._syncLabel();
      this._syncDisabled();
      this._button.addEventListener("click", this._onClick);
    }

    disconnectedCallback() {
      this._button.removeEventListener("click", this._onClick);
    }

    attributeChangedCallback(name) {
      if (name === "label") this._syncLabel();
      if (name === "disabled") this._syncDisabled();
    }

    _onClick = (event) => {
      if (this.hasAttribute("disabled")) {
        event.stopImmediatePropagation();
        return;
      }
      this.dispatchEvent(
        new CustomEvent("press", { bubbles: true, composed: true }),
      );
    };

    _syncLabel() {
      const label = this.getAttribute("label") || "";
      this._button.setAttribute("aria-label", label);
      this._button.setAttribute("title", label);
    }

    _syncDisabled() {
      this._button.disabled = this.hasAttribute("disabled");
    }
  }

  customElements.define("ui-icon-button", UiIconButton);
}
