# A magazine or newspaper in which Haggard's fiction was serialized or
# illustrated. Not a table: periodicals are derived from editions, using the
# edition's container_title when it is marked as a periodical, or else the
# title at the start of the edition name ("The Graphic, vol. 62, no. 1616").
# Only titles in TITLES count, so book series such as the Arrow Library or
# Newnes' Sixpenny Novels never appear here.
class Periodical
  TITLES = [
    "Adventure",
    "American Boy",
    "Arrowsmith’s Christmas Annual",
    "Atalanta Magazine",
    "Boston Sunday Advertiser",
    "Boston Sunday Post",
    "Cassell's Magazine",
    "Cassell's Magazine of Fiction",
    "Dawn of the Day",
    "Famous Fantastic Mysteries",
    "Harper's New Monthly Magazine",
    "Harper's Weekly",
    "Harry Furniss's Christmas Annual",
    "Hutchinson's Magazine",
    "Hutchinson's Story Magazine",
    "Illustrated London News",
    "Los Angeles Sunday Times",
    "New Story Magazine",
    "Pears' Annual",
    "Pearson's Magazine",
    "Pittsburgh Sunday Post",
    "San Francisco Chronicle",
    "San Francisco Examiner",
    "St. Louis Post-Dispatch",
    "Sunday Leader Magazine",
    "The African Review",
    "The Graphic",
    "The Idler",
    "The Lady's Realm",
    "The Longbow",
    "The New York Herald",
    "The Nugget Weekly",
    "The Pall Mall Magazine",
    "The Popular Magazine",
    "The Quiver",
    "The Red Magazine",
    "The Sandusky Register",
    "The Strand Magazine",
    "The Sunday Inter Ocean",
    "The Windsor Magazine",
    "The World"
  ].freeze

  attr_reader :title, :editions

  def self.title_for(edition)
    candidates = []
    candidates << edition.container_title if edition.container_type == "periodical"
    candidates << edition.name.to_s.squish.sub(/,?\s+(?:vol\.|no\.).*\z/i, "")
    candidates.compact_blank.each do |candidate|
      match = TITLES.find { |title| normalize(title) == normalize(candidate) }
      return match if match
    end
    nil
  end

  def self.normalize(text)
    text.to_s.tr("’", "'").squish.downcase
  end

  def self.slug_for(title)
    normalize(title).delete("'").parameterize
  end

  # Every periodical with at least one public edition, alphabetized without
  # a leading "The".
  def self.all
    Edition.publicly_visible
           .includes(:novel, illustrations: [:illustrator, { image_attachment: :blob }])
           .to_a
           .group_by { |edition| title_for(edition) }
           .except(nil)
           .map { |title, editions| new(title, editions) }
           .sort_by(&:sort_key)
  end

  def self.find(slug)
    all.find { |periodical| periodical.slug == slug } || raise(ActiveRecord::RecordNotFound)
  end

  def initialize(title, editions)
    @title = title
    @editions = Edition.in_publication_order(editions)
  end

  def slug
    self.class.slug_for(title)
  end

  def to_param
    slug
  end

  def sort_key
    title.sub(/\AThe\s+/, "").downcase
  end

  def novels
    editions.map(&:novel).uniq
  end

  # Novels in the order their first issue appeared, each with its issues.
  def runs
    editions.group_by(&:novel).map { |novel, issues| [novel, issues] }
  end

  def illustrations
    editions.flat_map { |edition| edition.illustrations.sort_by(&:page_sort_key) }
  end

  # Each publisher with its city: "Harper & Brothers, New York".
  def publishers
    editions.map { |edition| [edition.publisher, edition.publication_city].map { |part| part.to_s.squish }.compact_blank.join(", ") }
            .compact_blank.uniq
  end

  # The dates a work ran in this periodical, from its first issue to its
  # last: "7 July – 28 July 1888", "September 1894 – July 1895".
  def self.date_span(issues)
    first, last = [issues.first, issues.last].map { |issue| issue.publication_date.to_s.squish }
    return first.presence || last.presence if first.blank? || last.blank? || first == last

    # An issue date can itself be a range ("August 1919 - March 1920").
    range = /\s+[-–]\s+/
    first_year = first[/\d{4}\z/]
    first = first.split(range).first
    first = "#{first} #{first_year}" if first_year && !first.match?(/\d{4}\z/)
    last = last.split(range).last

    first_year = first[/\d{4}\z/]
    first = first.delete_suffix(first_year).strip if first_year && first_year == last[/\d{4}\z/]
    "#{first} – #{last}"
  end
end
