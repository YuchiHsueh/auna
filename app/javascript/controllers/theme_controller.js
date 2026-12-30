import { Controller } from "@hotwired/stimulus"

// Light/dark toggle. The layout's head script has already picked the theme (saved choice,
// else the system's) before first paint; this flips it and remembers the choice.
export default class extends Controller {
  connect() {
    this.sync()
  }

  toggle() {
    const next = this.current === "dark" ? "light" : "dark"
    document.documentElement.dataset.theme = next
    try { localStorage.setItem("theme", next) } catch (error) { /* storage blocked: keep it for this page only */ }
    this.sync()
  }

  sync() {
    this.element.setAttribute("aria-pressed", String(this.current === "dark"))
  }

  get current() {
    return document.documentElement.dataset.theme === "dark" ? "dark" : "light"
  }
}
