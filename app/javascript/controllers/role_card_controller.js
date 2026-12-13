import { Controller } from "@hotwired/stimulus"

// A player's role card (plays/_card) is a <details>: tap the cover to see
// it. "Hide it again" closes it, and so does leaving the page or putting
// the phone away (the tab going into the background), so a phone set down
// on the table doesn't show its role to the next person who picks it up.
export default class extends Controller {
  connect() {
    this.onHidden = () => { if (document.visibilityState === "hidden") this.hide() }
    document.addEventListener("visibilitychange", this.onHidden)
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.onHidden)
  }

  hide() {
    this.element.open = false
  }
}
