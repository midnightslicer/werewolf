import { Controller } from "@hotwired/stimulus"

// The voting screen's running tally: "Sam 3 · Skip 5", and what that means,
// the same way VoteResolver will count it: Skip (and any empty ballot) is
// counted like a candidate, the top name goes out only with more votes
// than Skip, and a tie at the top means no one does. A Mayor's decree
// overrides it all. Just a preview: the server decides.
export default class extends Controller {
  static targets = ["ballot", "decree", "summary"]
  static values = { skip: String, out: String, nobody: String, tie: String, empty: String, decree: String }

  connect() { this.update() }

  update() {
    const counts = new Map()
    let skips = 0
    for (const select of this.ballotTargets) {
      if (select.value === "") { skips++; continue }
      const name = this.nameFor(select)
      counts.set(name, (counts.get(name) || 0) + 1)
    }

    const ranked = [...counts.entries()].sort((a, b) => b[1] - a[1])
    const parts = ranked.map(([name, count]) => `${name} ${count}`)
    parts.push(`${this.skipValue} ${skips}`)

    let outcome
    const decree = this.decreeTargets.find((box) => box.checked)
    const decreeBallot = decree && this.ballotTargets.find((select) => select.name === `ballots[${decree.dataset.voter}]`)
    if (decreeBallot && decreeBallot.value !== "") {
      outcome = this.decreeValue.replace("%{name}", this.nameFor(decreeBallot))
    } else if (ranked.length === 0) {
      outcome = this.emptyValue
    } else {
      const top = ranked[0][1]
      const leaders = ranked.filter(([, count]) => count === top)
      if (skips >= top) outcome = this.nobodyValue
      else if (leaders.length > 1) outcome = this.tieValue
      else outcome = this.outValue.replace("%{name}", ranked[0][0])
    }
    this.summaryTarget.textContent = `${parts.join(" · ")}. ${outcome}`
  }

  // The chosen player's name (their own ballot reads "Sam (themselves)").
  nameFor(select) {
    const option = select.selectedOptions[0]
    return option.dataset.name || option.text
  }
}
