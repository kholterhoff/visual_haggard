require "test_helper"

class SerialRunOrderTest < ActiveSupport::TestCase
  setup do
    @novel = Novel.create!(name: "Serial Order Novel")
  end

  def edition(name, date)
    @novel.editions.create!(name: name, publication_date: date)
  end

  def order
    Edition.in_publication_order(@novel.editions.reload.to_a).map { |e| [e.name, e.publication_date] }
  end

  test "a serial crossing into a new year is not split by a book dated only by year" do
    edition("Book Edition", "1923")
    edition("Hutchinson's Magazine, vol. 8, no. 43", "January 1923")
    edition("Hutchinson's Magazine, vol. 7, no. 42", "December 1922")
    edition("Hutchinson's Magazine, vol. 7, no. 41", "November 1922")
    edition("Later Reprint", "1978")

    assert_equal [
      ["Hutchinson's Magazine, vol. 7, no. 41", "November 1922"],
      ["Hutchinson's Magazine, vol. 7, no. 42", "December 1922"],
      ["Hutchinson's Magazine, vol. 8, no. 43", "January 1923"],
      ["Book Edition", "1923"],
      ["Later Reprint", "1978"]
    ], order
  end

  test "two periodicals running at once each stay continuous" do
    edition("The New York Herald", "2 October 1910")
    edition("The New York Herald", "6 November 1910")
    edition("Boston Sunday Post", "30 October 1910")

    assert_equal ["The New York Herald", "The New York Herald", "Boston Sunday Post"], order.map(&:first)
  end

  test "issues of one periodical years apart are separate runs" do
    edition("The Graphic, vol. 1, no. 1", "January 1890")
    edition("The Graphic, vol. 30, no. 5", "May 1900")
    edition("Book Edition", "March 1895")

    assert_equal ["January 1890", "March 1895", "May 1900"], order.map(&:last)
  end
end
