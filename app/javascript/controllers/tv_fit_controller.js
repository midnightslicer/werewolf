import { Controller } from "@hotwired/stimulus"

// The TV must never scroll: the stylesheet makes a good
// first guess at the roster type size, but it can't see how many lines
// a long player name wraps to. Start from the CSS size and step down
// until the whole page fits the viewport, re-fitting whenever the
// window resizes or the streamed content changes.
export default class extends Controller {
  connect() {
    this.refit = () => requestAnimationFrame(() => this.fit())
    window.addEventListener("resize", this.refit)
    this.observer = new MutationObserver(this.refit)
    this.observer.observe(this.element, { childList: true, characterData: true, subtree: true })
    document.fonts?.ready?.then(this.refit)
    this.fit()
  }

  disconnect() {
    window.removeEventListener("resize", this.refit)
    this.observer.disconnect()
  }

  fit() {
    const roster = this.element.querySelector(".tv-roster")
    if (!roster) return
    roster.style.removeProperty("font-size")
    let size = parseFloat(getComputedStyle(roster).fontSize)
    while (this.overflows() && size > 9) {
      size -= 1
      roster.style.fontSize = `${size}px`
    }
  }

  overflows() {
    const root = document.documentElement
    return root.scrollHeight > root.clientHeight
  }
}
