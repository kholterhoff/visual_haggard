require "test_helper"

class EditionPageOrderTest < ActiveSupport::TestCase
  test "orders illustrations as they fall in the book" do
    edition = Novel.create!(name: "Page Order Novel").editions.create!(name: "Page Order Edition")
    # Entered deliberately out of order.
    [
      "End Material", "112", "", "Front Material", "9", "xvi", "Cover",
      "Frontispiece", "xiv", "Boards", "Dust Jacket", "45"
    ].each { |page| edition.illustrations.create!(name: "Plate #{page}", page_number: page) }

    assert_equal(
      ["Dust Jacket", "Boards", "Cover", "Frontispiece", "Front Material", "xiv", "xvi", "9", "45", "112", "End Material", ""],
      edition.reload.ordered_illustrations.map(&:page_number)
    )
  end

  test "illustrations sharing a page keep the order they were entered" do
    edition = Novel.create!(name: "Shared Page Novel").editions.create!(name: "Shared Page Edition")
    later = edition.illustrations.create!(id: 900_102, name: "Second on page 10", page_number: "10")
    earlier = edition.illustrations.create!(id: 900_101, name: "First on page 10", page_number: "10")

    assert_equal [earlier, later], edition.reload.ordered_illustrations
  end

  test "page labels are matched regardless of case and spacing" do
    illustration = Illustration.new(page_number: "  dust jacket ")
    assert_equal 0, illustration.page_sort_key.first
    assert_equal Illustration::ROMAN_PAGE_RANK, Illustration.new(page_number: "XIV").page_sort_key.first
    assert_equal 14, Illustration.new(page_number: "XIV").page_sort_key.second
  end
end
