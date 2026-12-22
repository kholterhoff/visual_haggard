require "test_helper"

class PrimaryNavigationTest < ActionDispatch::IntegrationTest
  test "the menu groups illustration and maker pages into drop-downs" do
    get covers_path

    assert_response :success
    menus = css_select(".site-nav-menu").to_h { |menu| [menu.at("summary").text, menu.css("a").map { |a| a["href"] }] }
    assert_equal [illustrators_path, engravers_path], menus["Illustrators"]
    assert_equal [illustrations_path, covers_path, periodicals_path, original_illustrations_path], menus["Illustrations"]
    assert_select ".site-nav summary.is-current", text: "Illustrations", count: 1
    assert_select %(.site-nav a[aria-current="page"]), text: "Covers and jackets", count: 1
  end

  test "covers page lists covers, boards, and jackets but not plates" do
    illustrator = Illustrator.create!(name: "Jacket Artist")
    edition = Novel.create!(name: "Jacket Novel").editions.create!(name: "Jacket Edition", publication_date: "1925")
    covers = ["Dust Jacket", "Cover", "Boards"].map do |place|
      edition.illustrations.create!(name: place, illustrator:, page_number: place)
    end
    plate = edition.illustrations.create!(name: "Norfolk jacket plate", illustrator:, page_number: "71")

    get covers_path
    covers.each { |cover| assert_select %(a[href="#{illustration_path(cover)}"]) }
    assert_select %(a[href="#{illustration_path(plate)}"]), count: 0
  end

  test "originals page links each original artwork" do
    illustrator = Illustrator.create!(name: "Original Artist")
    original = OriginalIllustration.create!(title: "Drawing", novel: Novel.create!(name: "Original Novel"), illustrator:)

    get original_illustrations_path
    assert_response :success
    assert_select %(a[href="#{original_illustration_path(original)}"]), text: /Drawing/
  end
end
