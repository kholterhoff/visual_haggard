require "test_helper"

class SearchSynonymsTest < ActiveSupport::TestCase
  test "every entry lists words and none is blank" do
    SearchSynonyms.entries.each do |term, words|
      assert words.any? && words.all?(&:present?), "#{term} needs at least one alternate"
    end
  end

  test "phrases stay together and single words split" do
    assert_equal ["half tone", "elephant"], SearchSynonyms.units_in("Half-tone elephant")
  end

  test "irregular plurals and alternates reach the tag" do
    assert_includes SearchSynonyms.word_forms("women"), "woman"
    assert_includes SearchSynonyms.terms_for("firearms"), "Gun"
    assert_includes SearchSynonyms.alternates_for("Woman"), "Women"
  end
end
