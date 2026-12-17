import { Controller } from "@hotwired/stimulus"

// Shows only the units of the selected location in the event form, and clears the others.
// The server validates this too; this just keeps the form honest.
export default class extends Controller {
  static targets = ["location", "group"]

  connect() {
    this.filter()
  }

  filter() {
    const selected = this.locationTarget.value
    this.groupTargets.forEach((group) => {
      const matches = group.dataset.locationId === selected
      group.hidden = !matches
      if (!matches) group.querySelectorAll("input[type=checkbox]").forEach((box) => { box.checked = false })
    })
  }
}
