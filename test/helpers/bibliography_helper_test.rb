require "test_helper"

class BibliographyHelperTest < ActionView::TestCase
  include ApplicationHelper
  include BibliographyHelper

  test "marks paragraphs after a Further Reading heading with a hanging-indent class" do
    html = normalized_simple_format(<<~HTML)
      <p>Essay text.</p>
      <h4>Further Reading</h4>
      <p style="margin-left:.5in;text-indent:-.5in">Haggard, H. Rider. <em>Days</em>.</p>
      <p>Pocock, Tom. <em>Lost Empire</em>.</p>
    HTML

    doc = Nokogiri::HTML::DocumentFragment.parse(html)
    assert_equal 2, doc.css("p.bibliography-entry").size
    assert_not doc.at_css("p:first-child")["class"].to_s.include?("bibliography-entry")
    assert_nil doc.at_css("[style]"), "inline styles are still sanitized away"
  end

  test "promotes a plain Further Reading line to a heading" do
    html = normalized_simple_format("Essay text.\r\n\r\nFurther Reading: \r\n<p>Pocock, Tom. <em>Lost Empire</em>.</p>")

    doc = Nokogiri::HTML::DocumentFragment.parse(html)
    assert_equal "Further Reading", doc.at_css("h4")&.text
    assert_equal 1, doc.css("p.bibliography-entry").size
  end

  test "stops marking entries at the next heading and leaves block quotes alone" do
    html = normalized_simple_format(<<~HTML)
      <h4>Further Reading</h4>
      <p>Entry.</p>
      <h4>Notes</h4>
      <p>Not an entry.</p>
      <blockquote><p>Quoted.</p></blockquote>
    HTML

    doc = Nokogiri::HTML::DocumentFragment.parse(html)
    assert_equal ["Entry."], doc.css("p.bibliography-entry").map(&:text)
    assert doc.at_css("blockquote p")
  end
end
