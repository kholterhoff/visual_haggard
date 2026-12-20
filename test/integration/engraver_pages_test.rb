require "test_helper"

class EngraverPagesTest < ActionDispatch::IntegrationTest
  test "illustration pages credit the illustrator first and the engraver beneath" do
    illustrator = Illustrator.create!(name: "Drawing Hand")
    engraver = Engraver.create!(name: "Block Cutter", kind: "person", illustrator:)
    edition = Novel.create!(name: "Engraver Novel").editions.create!(name: "Engraver Edition")
    illustration = edition.illustrations.create!(name: "Engraved plate", illustrator:, engraver:, print_maker_mark: "B. C. Sc.")

    get illustration_path(illustration)
    terms = css_select(".record-meta dt").map { |dt| dt.text.strip }
    assert_operator terms.index("Illustrator"), :<, terms.index("Engraver")
    assert_select %(a[href="#{engraver_path(engraver)}"]), text: "Block Cutter"

    get engraver_path(engraver)
    assert_response :success
    assert_select %(a[href="#{illustration_path(illustration)}"])
    assert_select %(a[href="#{illustrator_path(illustrator)}"])

    get engravers_path
    assert_select %(a[href="#{engraver_path(engraver)}"])

    get illustrator_path(illustrator)
    assert_select %(a[href="#{engraver_path(engraver)}"])
  end
end
