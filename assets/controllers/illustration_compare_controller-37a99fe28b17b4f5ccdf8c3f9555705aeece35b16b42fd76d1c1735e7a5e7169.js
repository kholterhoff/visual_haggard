import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["dialog", "grid", "card"]

  openAll(event) {
    this.showCards(this.cardTargets)
    this.open(event)
  }

  openPair(event) {
    const id = String(event.params.id)
    this.showCards(
      this.cardTargets.filter((card) => card.dataset.current === "true" || card.dataset.illustrationId === id)
    )
    this.open(event)
  }

  showCards(visibleCards) {
    this.cardTargets.forEach((card) => {
      card.hidden = !visibleCards.includes(card)
    })
    this.gridTarget.classList.toggle("is-pair", visibleCards.length === 2)
    this.gridTarget.scrollLeft = 0
  }

  open(event) {
    event.preventDefault()
    this.trigger = event.currentTarget
    if (!this.hasDialogTarget) return

    if (typeof this.dialogTarget.showModal === "function") {
      this.dialogTarget.showModal()
    } else {
      this.dialogTarget.setAttribute("open", "open")
    }

    this.syncTrigger(true)
  }

  close(event) {
    event?.preventDefault()
    if (!this.hasDialogTarget) return

    if (typeof this.dialogTarget.close === "function" && this.dialogTarget.open) {
      this.dialogTarget.close()
    } else {
      this.dialogTarget.removeAttribute("open")
      this.handleClose()
    }
  }

  handleCancel() {
    this.syncTrigger(false)
  }

  handleClose() {
    this.syncTrigger(false)

    const trigger = this.trigger
    if (trigger) {
      window.requestAnimationFrame(() => trigger.focus())
    }
  }

  closeOnBackdrop(event) {
    if (event.target !== this.dialogTarget) return

    const rect = this.dialogTarget.getBoundingClientRect()
    const clickedInsideDialog =
      event.clientX >= rect.left &&
      event.clientX <= rect.right &&
      event.clientY >= rect.top &&
      event.clientY <= rect.bottom

    if (!clickedInsideDialog) {
      this.close()
    }
  }

  syncTrigger(open) {
    if (!this.trigger?.hasAttribute("aria-expanded")) return

    this.trigger.setAttribute("aria-expanded", String(open))
  }
};
