import { Controller } from "@hotwired/stimulus"

// Filters and groups the illustration cards already on the page, so it works on
// the published static site. Choices are kept in the address bar for linking.
export default class extends Controller {
  static targets = ["grid", "card", "type", "maker", "arrange", "count", "definition", "empty"]

  connect() {
    const params = new URLSearchParams(window.location.search)
    const type = params.get("printing_type")
    const maker = params.get("print_maker")
    const arrange = params.get("arrange")

    if (type) this.check(this.typeTargets, type)
    if (maker) this.makerTarget.value = maker
    if (this.makerTarget.selectedIndex < 0) this.makerTarget.value = ""
    if (arrange) this.check(this.arrangeTargets, arrange)

    this.apply()
  }

  update() {
    this.apply()
    this.updateAddress()
  }

  reset() {
    this.check(this.typeTargets, "")
    this.check(this.arrangeTargets, "")
    this.makerTarget.value = ""
    this.update()
  }

  apply() {
    const typeInput = this.typeTargets.find((input) => input.checked)
    const type = typeInput?.dataset.printingTypeName || ""
    const maker = this.makerTarget.value
    const visible = this.cardTargets.filter((card) => {
      card.hidden = Boolean((type && card.dataset.printingType !== type) || (maker && card.dataset.printMaker !== maker))
      return !card.hidden
    })

    this.arrangeCards(visible)
    this.countTarget.textContent = `${visible.length.toLocaleString()} ${visible.length === 1 ? "illustration" : "illustrations"} shown`
    this.definitionTarget.textContent = type ? `${type}: ${typeInput.dataset.definition}` : ""
    this.emptyTarget.hidden = visible.length > 0
  }

  arrangeCards(visible) {
    const mode = this.arrangeTargets.find((input) => input.checked)?.value || ""
    this.gridTarget.querySelectorAll("[data-group-heading]").forEach((heading) => heading.remove())

    const ordered = document.createDocumentFragment()
    if (mode) {
      const groups = new Map()
      const attribute = mode === "printing_type" ? "printingType" : "printMaker"
      visible.forEach((card) => {
        const name = card.dataset[attribute] || ""
        if (!groups.has(name)) groups.set(name, [])
        groups.get(name).push(card)
      })

      Array.from(groups.keys())
        .sort((a, b) => (a === "") - (b === "") || a.localeCompare(b))
        .forEach((name) => {
          const cards = groups.get(name)
          ordered.append(this.heading(name || (mode === "printing_type" ? "Printing type not recorded" : "No engraver or printer identified"), cards.length), ...cards)
        })
    }

    const placed = new Set(mode ? visible : [])
    ordered.append(...this.cardsInArchiveOrder().filter((card) => !placed.has(card)))
    this.gridTarget.append(ordered)
  }

  cardsInArchiveOrder() {
    this.archiveOrder ||= [...this.cardTargets]
    return this.archiveOrder
  }

  heading(name, count) {
    const heading = document.createElement("h2")
    heading.className = "illustrations-group-heading"
    heading.dataset.groupHeading = ""
    heading.textContent = `${name} (${count.toLocaleString()})`
    return heading
  }

  updateAddress() {
    const url = new URL(window.location.href)
    const choices = {
      printing_type: this.typeTargets.find((input) => input.checked)?.value,
      print_maker: this.makerTarget.value,
      arrange: this.arrangeTargets.find((input) => input.checked)?.value
    }

    Object.entries(choices).forEach(([key, value]) => value ? url.searchParams.set(key, value) : url.searchParams.delete(key))
    window.history.replaceState(window.history.state, "", url)
  }

  check(inputs, value) {
    const match = inputs.find((input) => input.value === value && !input.disabled)
    if (match) match.checked = true
  }
};
