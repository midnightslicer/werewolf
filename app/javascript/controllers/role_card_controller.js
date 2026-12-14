import { Controller } from "@hotwired/stimulus"

// A player's role card (plays/_card) is a <details>: tap the cover to see
// it. "Hide it again" closes it, and so does leaving the page or putting
// the phone away (the tab going into the background), so a phone set down
// on the table doesn't show its role to the next person who picks it up.
//
// A live refresh morphs the page, and the server always renders the card
// covered: keepOpen stops that closing a card the player is reading.
export default class extends Controller {
  connect() {
    this.onHidden = () => { if (document.visibilityState === "hidden") this.hide() }
    this.keepOpen = (event) => {
      if (event.target === this.element && event.detail.attributeName === "open") event.preventDefault()
    }
    document.addEventListener("visibilitychange", this.onHidden)
    this.element.addEventListener("turbo:before-morph-attribute", this.keepOpen)
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.onHidden)
    this.element.removeEventListener("turbo:before-morph-attribute", this.keepOpen)
  }

  hide() {
    this.element.open = false
  }
}
