import { Controller } from "@hotwired/stimulus"

// Sends its form as soon as a field changes: the table's role menus, where
// picking a role is the whole edit. (No inline onchange: the content
// security policy blocks inline scripts.)
export default class extends Controller {
  submit() {
    this.element.requestSubmit()
  }
}
