import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Live pages (the TV, a player's card, the GM's game) only hear what's
// broadcast while they're connected. A TV left on all evening, or a phone
// that slept, misses whatever happened while its connection was down, and
// nothing resends it. So when a <turbo-cable-stream-source> on the page
// connects again after dropping, fetch the page afresh (a morph refresh,
// so nothing jumps).
export default class extends Controller {
  connect() {
    this.dropped = false
    this.observer = new MutationObserver((mutations) => {
      for (const { target } of mutations) {
        if (target.localName !== "turbo-cable-stream-source") continue
        if (!target.hasAttribute("connected")) {
          this.dropped = true
        } else if (this.dropped) {
          this.dropped = false
          Turbo.visit(window.location.href, { action: "replace" })
        }
      }
    })
    this.observer.observe(this.element, { subtree: true, attributes: true, attributeFilter: ["connected"] })
  }

  disconnect() {
    this.observer.disconnect()
  }
}
