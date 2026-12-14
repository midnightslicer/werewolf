import { Controller } from "@hotwired/stimulus"

// The TV fills the whole screen and never scrolls. The roster takes
// whatever height the headline and news leave, and this picks how many
// columns to split it into so each player's tile is as big as it can be:
// 4 players get four huge tiles, 16 get a 6 × 3 grid. It hands the tile
// size to the stylesheet (--tv-unit), which sizes the avatar and name from
// it, so tiles grow to fill as well as shrink. Plain custom properties, not
// container queries: TV browsers are often an old Chromium.
//
// Live updates morph the screen (User#broadcast_tv), which would strip the
// fitted layout this sets, since the server never renders it: keepFit
// spares those attributes. The refit after a change runs straight from the
// MutationObserver, before the browser paints, so the roster never shows
// unfitted for a frame.
const FIT_ATTRIBUTES = ["style", "data-shape"]

export default class extends Controller {
  static targets = ["roster"]

  connect() {
    this.refit = () => {
      cancelAnimationFrame(this.frame)
      this.frame = requestAnimationFrame(() => this.fit())
    }
    this.keepFit = (event) => {
      const { target, detail } = event
      if (target.matches?.("[data-tv-fit-target~=roster]") && FIT_ATTRIBUTES.includes(detail.attributeName)) {
        event.preventDefault()
      }
    }
    window.addEventListener("resize", this.refit)
    this.element.addEventListener("turbo:before-morph-attribute", this.keepFit)
    this.observer = new MutationObserver(() => this.fit())
    this.observer.observe(this.element, { childList: true, subtree: true, characterData: true })
    document.fonts?.ready?.then(this.refit)
    this.fit()
  }

  disconnect() {
    window.removeEventListener("resize", this.refit)
    this.element.removeEventListener("turbo:before-morph-attribute", this.keepFit)
    this.observer.disconnect()
    cancelAnimationFrame(this.frame)
  }

  fit() {
    this.rosterTargets.forEach((roster) => this.fitRoster(roster))
  }

  fitRoster(roster) {
    const count = roster.children.length
    if (!count) return
    const { width, height } = roster.getBoundingClientRect()
    if (!width || !height) return

    const gap = parseFloat(getComputedStyle(roster).columnGap) || 0
    let best = { cols: 1, score: 0 }
    for (let cols = 1; cols <= count; cols++) {
      const rows = Math.ceil(count / cols)
      const cellWidth = (width - gap * (cols - 1)) / cols
      const cellHeight = (height - gap * (rows - 1)) / rows
      // A tile reads best a little wider than tall; score by the biggest
      // such tile that fits the cell.
      const score = Math.min(cellWidth / 1.2, cellHeight)
      if (score > best.score) best = { cols, score }
    }
    const cols = best.cols
    const rows = Math.ceil(count / cols)
    const cellWidth = (width - gap * (cols - 1)) / cols
    const cellHeight = (height - gap * (rows - 1)) / rows
    // Wide, short tiles (lots of players on a small screen) put the avatar
    // beside the name; otherwise it sits big above it.
    const shape = cellWidth > cellHeight * 2.2 ? "row" : "tile"
    const unit = shape === "row" ? cellHeight : Math.min(cellWidth / 1.2, cellHeight)
    this.set(roster, "--tv-cols", cols)
    this.set(roster, "--tv-rows", rows)
    this.set(roster, "--tv-unit", `${Math.floor(unit)}px`)
    if (roster.dataset.shape !== shape) roster.dataset.shape = shape
  }

  // Only writes what changed, so a refit that changes nothing is free.
  set(element, property, value) {
    if (element.style.getPropertyValue(property) !== String(value)) element.style.setProperty(property, value)
  }
}
