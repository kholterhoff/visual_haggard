require "test_helper"

class SearchRegressionTest < ActionDispatch::IntegrationTest
  test "search smoke test returns illustration novel and illustrator results" do
    novel = Novel.create!(name: "Search Guard Novel", description: "A search regression novel about a shipwreck.")
    edition = novel.editions.create!(name: "Search Guard Edition", publisher: "Archive Press")
    illustrator = Illustrator.create!(name: "Search Guard Illustrator", bio: "Known for shipwreck illustration.")
    illustration = edition.illustrations.create!(
      name: "Shipwreck plate",
      illustrator: illustrator,
      image_url: "https://example.com/shipwreck-plate.jpg",
      description: "A shipwreck crashes against the rocks."
    )

    get search_path, params: { search: "shipwreck" }

    assert_response :success
    assert_select %(div.search-page[data-controller="pagefind-search"][data-pagefind-ignore="all"])
    assert_select %(div[data-pagefind-search-target="fallback"][data-fallback-query-rendered="true"])
    assert_select %(#search-illustrations a.search-card.search-card--illustration[href="#{illustration_path(illustration)}"])
    assert_select %(#search-novels a.search-card[href="#{novel_path(novel)}"])
    assert_select %(#search-illustrators a.search-card.search-card--illustrator[href="#{illustrator_path(illustrator)}"])
    assert_select ".search-hero-panel h2", text: "shipwreck"
  end

  test "search fallback preserves inline work-title formatting in excerpts" do
    novel = Novel.create!(
      name: "Search Formatting Novel",
      description: <<~HTML
        <cite class="work-title">Search Formatting Novel</cite> belongs beside <cite class="work-title">She</cite> in the archive.
      HTML
    )
    novel.editions.create!(name: "Search Formatting Edition")

    get search_path, params: { search: "belongs" }

    assert_response :success
    assert_select %(#search-novels a.search-card[href="#{novel_path(novel)}"] .search-card-excerpt cite.work-title), text: "Search Formatting Novel"
    assert_select %(#search-novels a.search-card[href="#{novel_path(novel)}"] .search-card-excerpt cite.work-title), text: "She"
  end

  test "synonyms, plurals, and engravers find tagged illustrations without loose matches" do
    edition = Novel.create!(name: "Synonym Novel").editions.create!(name: "Synonym Edition")
    plate = edition.illustrations.create!(
      name: "Plate one", tag_list: "Woman, Gun", printing_type: "Halftone", engraver: Engraver.find_or_create_by!(name: "Swan Electric Engraving Company", kind: "firm")
    )
    edition.illustrations.create!(name: "Plate two", tag_list: "Manor house", printing_type: "Wood engraving")

    ["women", "firearm", "Swantype", "half-tone", "women halftone"].each do |query|
      assert_equal [plate.id], ArchiveSearch.new(query:, page: 1).illustrations.map(&:id), query
    end
    assert_equal 0, ArchiveSearch.new(query: "man", page: 1).illustration_count
  end

  test "printing type radio buttons narrow illustration results" do
    edition = Novel.create!(name: "Radio Novel").editions.create!(name: "Radio Edition")
    halftone = edition.illustrations.create!(name: "Zebra one", printing_type: "Halftone")
    engraving = edition.illustrations.create!(name: "Zebra two", printing_type: "Wood engraving")

    get search_path, params: { search: "zebra", printing_type: "halftone" }

    assert_response :success
    assert_select %(#search-illustrations input[type="radio"][name="printing_type"][value="halftone"][checked])
    assert_select %(#search-illustrations input[type="radio"][name="printing_type"]), count: PrintingType::ALL.size + 1
    assert_select %(#search-illustrations a[href="#{illustration_path(halftone)}"])
    assert_select %(#search-illustrations a[href="#{illustration_path(engraving)}"]), count: 0

    get illustration_path(halftone)
    assert_select %([data-pagefind-filter*="printing_type"])
    assert_select %(a[href="#{illustrations_path(printing_type: "halftone")}"]), text: "Halftone"

    get illustrations_path
    assert_select %(input[type="radio"][name="printing_type"]), count: PrintingType::ALL.size + 1
    assert_select %(a[data-printing-type="Halftone"][href="#{illustration_path(halftone)}"])
  end
end
