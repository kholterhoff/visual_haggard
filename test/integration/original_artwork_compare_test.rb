require "test_helper"

class OriginalArtworkCompareTest < ActionDispatch::IntegrationTest
  setup do
    novel = Novel.create!(name: "Compared Novel")
    illustrator = Illustrator.create!(name: "Compared Artist")
    @original = OriginalIllustration.create!(title: "Compared drawing", novel:, illustrator:, image_url: "https://example.com/original.jpg")
    attributes = { illustrator:, original_illustration: @original, identical_image_group: "compared" }
    @sole_edition = novel.editions.create!(name: "Sole edition", publication_date: "1920")
    @print = @sole_edition.illustrations.create!(name: "Print", image_url: "https://example.com/print.jpg", **attributes)
    @other_edition = novel.editions.create!(name: "Other edition", publication_date: "1888")
    @variant = @other_edition.illustrations.create!(name: "Variant", image_url: "https://example.com/variant.jpg", **attributes)
    @other_edition.illustrations.create!(name: "Unrelated", image_url: "https://example.com/unrelated.jpg")
  end

  test "illustration page compares the print with its original" do
    get illustration_path(@print)

    assert_response :success
    assert_related_sections
  end

  test "original artwork page compares it with each print" do
    get original_illustration_path(@original)

    assert_response :success
    assert_select "section.original-illustration-printed-section" do
      assert_select "button.illustration-card-compare", count: 2
      assert_select %(dialog a[href="#{original_illustration_path(@original)}"][data-current="true"]), count: 1
      [@print, @variant].each do |print|
        assert_select %(button[data-illustration-compare-id-param="#{print.id}"]), count: 1
        assert_select %(dialog a[data-illustration-id="#{print.id}"][data-current="false"]), count: 1
      end
    end
  end

  test "original artwork page shows editor's notes only when present" do
    get original_illustration_path(@original)
    assert_select "dt", text: "Editor's Notes", count: 0

    @original.update!(editor_notes: 'Cover art for <a href="https://example.com/book">a book</a>.')
    get original_illustration_path(@original)
    assert_select "dt", text: "Editor's Notes", count: 1
    assert_select ".record-meta dd a[href='https://example.com/book']", text: "a book"
  end

  test "edition page shows versions only when it has one illustration" do
    get edition_path(@sole_edition)
    assert_response :success
    assert_related_sections

    get edition_path(@other_edition)
    assert_response :success
    assert_select "dialog", count: 0
  end

  private

  def assert_related_sections
    original_id = "original-#{@original.id}"
    assert_select "section.illustration-original-artwork-section" do
      assert_select %(button[data-illustration-compare-id-param="#{original_id}"]), text: "Compare side by side"
      assert_select "dialog a", count: 2
      assert_select %(dialog a[data-illustration-id="#{@print.id}"][data-current="true"]), count: 1
      assert_select %(dialog a[data-illustration-id="#{original_id}"][data-current="false"]), count: 1
    end
    assert_select "section.illustration-identical-images dialog a", count: 3
    assert_select %(section.illustration-identical-images button[data-illustration-compare-id-param="#{@variant.id}"]), count: 1
  end
end
