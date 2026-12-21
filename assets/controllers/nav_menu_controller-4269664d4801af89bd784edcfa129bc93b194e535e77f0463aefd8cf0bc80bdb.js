import { Controller } from "@hotwired/stimulus"

// Closing behavior for the top-menu drop-downs, which open natively as <details>.
export default class extends Controller {
  close() {
    this.element.open = false
  }

  closeOnOutside(event) {
    if (!this.element.contains(event.target)) this.close()
  }

  closeWithKey(event) {
    if (!this.element.open) return

    event.stopPropagation()
    this.close()
    this.element.querySelector("summary").focus()
  }
};
