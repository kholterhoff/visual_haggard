require "test_helper"

class IllustrationPrintingTypeTest < ActiveSupport::TestCase
  setup do
    @edition = Novel.create!(name: "Printing Novel").editions.create!(name: "Printing Edition")
  end

  test "accepts only listed printing types" do
    illustration = @edition.illustrations.build(name: "Plate", printing_type: "Halftone", printing_type_certainty: "certain")
    assert illustration.valid?

    illustration.printing_type = "Fancy print"
    assert_not illustration.valid?
    illustration.printing_type = nil
    assert illustration.valid?
  end

  test "search alternates cover tags, printing type, and engraver" do
    illustration = @edition.illustrations.create!(
      name: "Plate", tag_list: "Gun", printing_type: "Halftone", engraver: Engraver.create!(name: "Swan Electric Engraving Company", kind: "firm")
    )

    assert_includes illustration.search_alternates, "firearm"
    assert_includes illustration.search_alternates, "half-tone"
    assert_includes illustration.search_alternates, "Swantype"
  end
end
