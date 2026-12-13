# Gives "Further Reading" lists in editor-written rich text their hanging
# indent. The legacy records set the indent with inline styles, which the
# sanitizer strips, so entries are marked with a class after sanitizing.
module BibliographyHelper
  BIBLIOGRAPHY_HEADING = /\A\s*(?:further reading|works cited|bibliography)\s*:?\s*\z/i
  TRAILING_BIBLIOGRAPHY_LABEL = /\s*\b(further reading|works cited|bibliography)\s*:?\s*\z/i
  HEADING_TAGS = %w[h2 h3 h4].freeze

  def mark_bibliography_entries(html)
    fragment = Nokogiri::HTML::DocumentFragment.parse(html.to_s)
    in_bibliography = false

    fragment.children.to_a.each do |node|
      next unless node.element?

      if HEADING_TAGS.include?(node.name)
        in_bibliography = node.text.match?(BIBLIOGRAPHY_HEADING)
      elsif node.name == "p" && in_bibliography
        node["class"] = [node["class"], "bibliography-entry"].compact.join(" ")
      elsif node.name == "p" && (label = split_trailing_bibliography_label(node))
        # A few records use a plain "Further Reading:" line instead of a heading,
        # sometimes run into the end of the essay's last paragraph.
        heading = Nokogiri::XML::Node.new("h4", fragment.document)
        heading.content = label
        node.add_next_sibling(heading)
        node.unlink if node.text.strip.empty? && node.element_children.empty?
        in_bibliography = true
      end
    end

    fragment.to_html.html_safe
  end

  private

  def split_trailing_bibliography_label(paragraph)
    last_text = paragraph.children.reverse.find { |child| !(child.text? && child.text.strip.empty?) }
    return unless last_text&.text?

    match = last_text.text.match(TRAILING_BIBLIOGRAPHY_LABEL)
    return unless match

    last_text.content = last_text.text[0...match.begin(0)]
    match[1].sub(/\A\w/, &:upcase).gsub(/\b(reading|cited)\b/i) { |w| w.capitalize }
  end
end
