import { Controller } from "@hotwired/stimulus"

// Closes a <details> dropdown (the nav's account menu) when you press
// outside it or press Escape; <details> handles opening by itself.
//
// "Outside" listens for pointerdown, not click: iOS Safari doesn't send a
// click to the document for a tap on plain page (no link or button there),
// so a click listener never heard taps on the empty page around the menu.
export default class extends Controller {
  outside(event) {
    if (this.element.open && !this.element.contains(event.target)) this.element.open = false
  }

  close() {
    if (!this.element.open) return
    this.element.open = false
    this.element.querySelector("summary")?.focus()
  }

  // turbo:before-cache: keep it out of the snapshot open, or Back (and the
  // instant preview of this page) would show the menu still hanging open.
  reset() {
    this.element.open = false
  }
}
