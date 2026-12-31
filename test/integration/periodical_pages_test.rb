require "test_helper"

class PeriodicalPagesTest < ActionDispatch::IntegrationTest
  test "periodicals are grouped from edition names and list their works and plates by issue" do
    illustrator = Illustrator.create!(name: "Serial Artist")
    novel = Novel.create!(name: "Serial Novel")
    later = novel.editions.create!(name: "The Graphic, vol. 62, no. 1608", publication_date: "14 July 1900",
                                  publisher: "The Graphic Office", publication_city: "London")
    earlier = novel.editions.create!(name: "The Graphic, vol. 62, no. 1607", publication_date: "7 July 1900")
    plate = later.illustrations.create!(name: "A serial plate", illustrator:, page_number: "41")
    novel.editions.create!(name: "Arrow Library No. 124", publication_date: "1900")
    novel.editions.create!(name: "Sketch Edition", container_type: "periodical", container_title: "Harper's Weekly", publication_date: "3 March 1888")

    get periodicals_path
    assert_response :success
    assert_select %(a[href="#{periodical_path("the-graphic")}"]), text: "The Graphic"
    assert_select %(a[href="#{periodical_path("harpers-weekly")}"]), text: "Harper's Weekly"
    assert_select "body", text: /Arrow Library/, count: 0
    assert_select "body", text: /The Graphic Office, London/

    get periodical_path("the-graphic")
    assert_response :success
    assert_select %(a[href="#{illustration_path(plate)}"])
    titles = css_select(".periodical-issue-title a").map { |a| a["href"] }
    assert_equal [edition_path(earlier), edition_path(later)], titles

    get periodical_path("not-a-periodical")
    assert_response :not_found
  end
  test "newspapers and magazines from the southafricabooks.com serials have pages of their own" do
    novel = Novel.create!(name: "Newspaper Novel")
    novel.editions.create!(name: "American Boy, vol. 106, no. 10", publication_date: "October 1932")
    novel.editions.create!(name: "San Francisco Examiner", container_type: "periodical", container_title: "San Francisco Examiner", publication_date: "23 March 1919")
    novel.editions.create!(name: "Cassell's Magazine of Fiction", publication_date: "March - October 1919")

    %w[american-boy san-francisco-examiner cassells-magazine-of-fiction].each do |slug|
      get periodical_path(slug)
      assert_response :success
    end
    get periodical_path("cassells-magazine")
    assert_response :not_found
  end

  test "a run ending in an undated group of issues reads as one span of dates" do
    issue = Struct.new(:publication_date)
    span = ->(*dates) { Periodical.date_span(dates.map { |date| issue.new(date) }) }

    assert_equal "July 1919 – March 1920", span["July 1919", "August 1919 - March 1920"]
    assert_equal "March – December 1919", span["March - October 1919", "December 1919"]
    assert_equal "March - October 1919", span["March - October 1919"]
    assert_equal "7 July – 28 July 1888", span["7 July 1888", "28 July 1888"]
  end
end
