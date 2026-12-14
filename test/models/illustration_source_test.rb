require "test_helper"

class IllustrationSourceTest < ActiveSupport::TestCase
  setup do
    @edition = Novel.create!(name: "Credit Novel").editions.create!(name: "Credit Edition", source: "The Edition Collection")
  end

  test "a new illustration inherits its edition's source" do
    assert_equal "The Edition Collection", @edition.illustrations.create!(name: "Plate").source
  end

  test "an illustration keeps its own source" do
    plate = @edition.illustrations.create!(name: "Plate", source: "The Plate Collection")

    assert_equal "The Plate Collection", plate.credit_source
    assert_equal ["The Edition Collection", "The Plate Collection"], @edition.reload.credit_sources
  end

  test "a blank source falls back to the edition and Unknown is never credited" do
    plate = @edition.illustrations.create!(name: "Plate")
    plate.update_columns(source: nil)
    assert_equal "The Edition Collection", plate.reload.credit_source

    @edition.update!(source: "Unknown")
    plate.update_columns(source: "Unknown")
    assert_nil plate.reload.credit_source
    assert_empty @edition.reload.credit_sources
  end
end
