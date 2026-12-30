require "test_helper"

class ApplicationHelperTest < ActionView::TestCase
  test "linked_source returns nil for blank text" do
    assert_nil linked_source(nil)
    assert_nil linked_source("")
  end

  test "linked_source leaves plain text unchanged" do
    assert_equal "Private collection, Norfolk", linked_source("Private collection, Norfolk")
  end

  test "linked_source turns bare URLs into links" do
    result = linked_source("Purchased from https://www.southafricabooks.com/h-rider-haggard in 2020.")

    assert_includes result, %(<a href="https://www.southafricabooks.com/h-rider-haggard">https://www.southafricabooks.com/h-rider-haggard</a>)
    assert_includes result, "Purchased from "
    assert_includes result, " in 2020."
  end

  test "linked_source links a site credited by name to its www address" do
    assert_equal %(<a href="https://www.southafricabooks.com">southafricabooks.com</a>), linked_source("southafricabooks.com")
  end

  test "linked_source keeps trailing punctuation out of the link" do
    result = linked_source("See https://example.com/page.")

    assert_includes result, %(<a href="https://example.com/page">https://example.com/page</a>.)
  end

  test "linked_source preserves hand-written anchor tags" do
    result = linked_source(%(From <a href="https://example.com/listing">South Africa Books</a>.))

    assert_includes result, %(<a href="https://example.com/listing">South Africa Books</a>)
  end

  test "linked_source strips unsafe markup" do
    result = linked_source(%(<script>alert("x")</script>Bought at auction))

    assert_not_includes result, "<script"
    assert_includes result, "Bought at auction"
  end

  test "linked_source strips unsafe attributes from anchor tags" do
    result = linked_source(%(<a href="https://example.com" onclick="steal()">Shop</a>))

    assert_not_includes result, "onclick"
    assert_includes result, %(href="https://example.com")
  end

  test "linked_source escapes html in plain text with URLs" do
    result = linked_source(%(<b>bold</b> claim https://example.com))

    assert_not_includes result, "<b>"
    assert_includes result, %(<a href="https://example.com">https://example.com</a>)
  end
end
