class Edition < ApplicationRecord
  include AssignsLowestAvailableId
  include SafeUrlFields

  LEGACY_S3_ROOT = "https://s3-us-west-2.amazonaws.com/haggard".freeze
  UNKNOWN_PUBLICATION_DATES = ["Unknown", "None", "NA", "N/A", "n. d.", "n.d."].freeze
  TEST_PLACEHOLDER_NAME = "Illustrator Edition".freeze
  GENERATED_PLACEHOLDER_NAME = "First Edition".freeze
  STRING_MAXIMUM = 255
  CONTAINER_TYPES = {
    "book" => "Book",
    "periodical" => "Periodical"
  }.freeze

  belongs_to :novel
  # Explicit order: without it Postgres returns rows in physical storage
  # order, which shifts whenever a row is updated. Lower ids come first, so an
  # edition's cover or front page is entered (or renumbered) to the lowest id.
  has_many :illustrations, -> { order(:id) }, dependent: :destroy
  has_many :blog_posts, dependent: :destroy

  has_one_attached :cover_image, dependent: :purge_later

  # Admin file uploads are pushed straight to the legacy S3 bucket rather than
  # Active Storage so the resulting URLs survive static publishes.
  attr_accessor :cover_image_upload

  after_save :store_cover_image_upload_in_legacy_s3

  validates :novel, presence: true
  validates :name, presence: true, length: { maximum: STRING_MAXIMUM }
  validates :publisher, :publication_date, :publication_city, :source, :long_name,
            length: { maximum: STRING_MAXIMUM }, allow_blank: true
  validates :container_title, length: { maximum: STRING_MAXIMUM }, allow_blank: true
  validates :cover_url, :cover_thumbnail_url,
            length: { maximum: STRING_MAXIMUM }, allow_blank: true
  validates :container_type, inclusion: { in: CONTAINER_TYPES.keys }, allow_blank: true
  validates_http_url_or_legacy_reference :cover_url, :cover_thumbnail_url
  validate :validate_cover_image_upload

  include PgSearch::Model
  pg_search_scope :search_by_name_and_publisher,
    against: [:name, :publisher, :publication_city],
    using: {
      tsearch: { prefix: true }
    }

  scope :generated_placeholder_records, lambda {
    left_outer_joins(:illustrations, :blog_posts)
      .where(
        name: GENERATED_PLACEHOLDER_NAME,
        publication_date: "Unknown",
        publisher: "Unknown",
        publication_city: [nil, ""],
        source: [nil, ""],
        long_name: [nil, ""],
        cover_url: [nil, ""],
        cover_thumbnail_url: [nil, ""],
        image_file_name: [nil, ""]
      )
      .group("editions.id")
      .having("COUNT(DISTINCT illustrations.id) = 0")
      .having("COUNT(DISTINCT blog_posts.id) = 0")
  }

  scope :test_placeholder_records, lambda {
    left_outer_joins(:blog_posts, illustrations: :illustrator)
      .where(
        name: TEST_PLACEHOLDER_NAME,
        publication_date: [nil, ""],
        publisher: [nil, ""],
        publication_city: [nil, ""],
        source: [nil, ""],
        long_name: [nil, ""],
        cover_url: [nil, ""],
        cover_thumbnail_url: [nil, ""],
        image_file_name: [nil, ""]
      )
      .group("editions.id")
      .having("COUNT(DISTINCT blog_posts.id) = 0")
      .having("COUNT(DISTINCT illustrations.id) > 0")
      .having(Edition.test_placeholder_having_sql)
  }

  scope :publicly_visible, lambda {
    joins(:novel)
      .merge(Novel.publicly_visible)
      .where.not(id: generated_placeholder_records.select(:id))
      .where.not(id: test_placeholder_records.select(:id))
  }

  def self.ransackable_associations(_auth_object = nil)
    %w[blog_posts illustrations novel]
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[
      container_title
      container_type
      created_at
      id
      name
      novel_id
      publication_city
      publication_date
      publisher
      source
      updated_at
    ]
  end

  def legacy_cover_reference
    cover_url.presence || image_file_name.presence || cover_thumbnail_url.presence
  end

  def resolved_cover_url(style: :original)
    return paperclip_cover_url(style:) if image_file_name.present?
    return DbImageUrlResolver.new(cover_url).preferred_public_url if cover_url.present?
    return DbImageUrlResolver.new(cover_thumbnail_url).preferred_public_url if cover_thumbnail_url.present?

    nil
  end

  def cover_source_candidates
    candidates = []
    candidates << paperclip_cover_url(style: :original) if image_file_name.present?
    candidates << paperclip_cover_url(style: :thumb) if image_file_name.present?
    candidates << DbImageUrlResolver.new(cover_url).preferred_public_url if cover_url.present?
    candidates << DbImageUrlResolver.new(cover_thumbnail_url).preferred_public_url if cover_thumbnail_url.present?
    candidates.compact.uniq
  end

  # Illustrations as they fall in the book: jacket, boards, cover, front
  # material, numbered pages, end material. See Illustration#page_sort_key.
  def ordered_illustrations
    illustrations.sort_by(&:page_sort_key)
  end

  def display_cover_source(style: :original)
    cover_image.attached? ? cover_image : resolved_cover_url(style:)
  end

  def cover_related_illustration(style: :original)
    illustrations_for_cover_selection
      .select { |illustration| illustration.cover_related? && illustration.display_image_source(style:).present? }
      .min_by { |illustration| [cover_related_priority(illustration), illustration.id] }
  end

  def cover_carousel_source(style: :original)
    display_cover_source(style:) || cover_related_illustration(style:)&.display_image_source(style:)
  end

  def cover_source_priority
    return 0 if cover_image.attached?
    return 1 if image_file_name.present?
    return 2 if absolute_cover_reference?(cover_url)
    return 3 if absolute_cover_reference?(cover_thumbnail_url)
    return 4 if cover_url.present?
    return 5 if cover_thumbnail_url.present?

    6
  end

  def display_title
    name.presence || publication_date.presence || "Untitled Edition"
  end

  # Every collection or library credited in this edition: the edition's own
  # source (its cover) followed by any other credits on its illustrations.
  def credit_sources
    [source, *illustrations.map(&:source)]
      .map { |value| value.to_s.strip }
      .reject { |value| value.blank? || value == "Unknown" }
      .uniq
  end

  def publication_citation
    parts = []
    parts << publication_city if publication_city.present?
    parts << publisher if publisher.present? && publisher != "Unknown"
    details = parts.join(": ")

    if publication_date.present? && publication_date != "Unknown"
      details = details.present? ? "#{details}, #{publication_date}." : publication_date.to_s
    elsif details.present?
      details = "#{details}."
    end

    details.presence
  end

  def container_type_label
    CONTAINER_TYPES[container_type]
  end

  def publication_year_value
    publication_date_parts[:year]
  end

  # Consecutive issues of one periodical more than this far apart are treated
  # as separate serial runs.
  SERIAL_RUN_GAP_MONTHS = 24

  # Editions in publication order, except that each serial run (dated issues
  # of the same periodical) stays together at the position of its first issue.
  # Without this, a book dated only by year (e.g. "1923") sorts ahead of the
  # January 1923 issue and splits a serial that crosses into the new year.
  def self.in_publication_order(editions)
    sorted = editions.sort_by(&:publication_sort_key)
    run_for = {}.compare_by_identity
    open_runs = {}

    sorted.each do |edition|
      key = edition.serial_run_key
      next unless key

      run = open_runs[key]
      if run.nil? || edition.publication_month_index - run.last.publication_month_index > SERIAL_RUN_GAP_MONTHS
        run = []
        open_runs[key] = run
      end
      run << edition
      run_for[edition] = run
    end

    sorted.each_with_object([]) do |edition, ordered|
      run = run_for[edition]
      if run.nil?
        ordered << edition
      elsif run.first.equal?(edition)
        ordered.concat(run)
      end
    end
  end

  # The periodical an issue belongs to ("Hutchinson's Magazine" for
  # "Hutchinson's Magazine, vol. 6, no. 33"), or nil when the edition is not a
  # dated issue.
  def serial_run_key
    return unless publication_date_parts[:year] && publication_date_parts[:mon]

    name.to_s.sub(/,?\s+(?:vol\.|no\.).*\z/im, "").squish.downcase.presence
  end

  def publication_month_index
    publication_date_parts[:year] * 12 + publication_date_parts[:mon]
  end

  def publication_sort_key
    parts = publication_date_parts
    year = parts[:year]
    month = parts[:mon] || 0
    day = parts[:mday] || 0

    [year.nil? ? 1 : 0, year || Float::INFINITY, month, day, publication_date.to_s.downcase, id]
  end

  def synthetic_placeholder?
    generated_placeholder? || test_placeholder?
  end

  def test_placeholder?
    name == TEST_PLACEHOLDER_NAME &&
      publication_date.blank? &&
      publisher.blank? &&
      publication_city.blank? &&
      source.blank? &&
      long_name.blank? &&
      cover_url.blank? &&
      cover_thumbnail_url.blank? &&
      image_file_name.blank? &&
      illustrations.any? &&
      illustrations.all?(&:test_placeholder?) &&
      blog_posts.empty?
  end

  def self.test_placeholder_having_sql
    sanitize_sql_array(
      [
        <<~SQL.squish,
          COUNT(DISTINCT CASE
            WHEN illustrations.name = ?
             AND COALESCE(illustrations.description, '') = ''
             AND COALESCE(illustrations.page_number, '') = ''
             AND illustrations.image_url = ?
             AND illustrators.name = ?
            THEN illustrations.id
          END) = COUNT(DISTINCT illustrations.id)
        SQL
        Illustration::REPRESENTATIVE_PLACEHOLDER_NAME,
        Illustration::TEST_PLACEHOLDER_IMAGE_URL,
        Illustrator::PLACEHOLDER_NAME
      ]
    )
  end

  private

  def validate_cover_image_upload
    return if cover_image_upload.blank?

    unless cover_image_upload.respond_to?(:original_filename) && cover_image_upload.respond_to?(:read)
      errors.add(:cover_image_upload, "must be an uploaded file")
      return
    end

    unless cover_image_upload.content_type.to_s.start_with?("image/")
      errors.add(:cover_image_upload, "must be an image file")
    end

    unless LegacyS3ImageUploader.configured?
      errors.add(:cover_image_upload, "cannot be stored because AWS S3 credentials are missing. Set AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY (or add them to Rails credentials under aws:).")
    end
  end

  def store_cover_image_upload_in_legacy_s3
    file = cover_image_upload
    return if file.blank?

    filename = sanitized_upload_filename(file)
    file.rewind
    LegacyS3ImageUploader.upload(
      key: "editions/images/#{legacy_id_partition}/original/#{filename}",
      io: file,
      content_type: file.content_type
    )

    timestamp = Time.current
    update_columns(
      image_file_name: filename,
      image_content_type: file.content_type,
      image_file_size: file.size,
      image_updated_at: timestamp,
      updated_at: timestamp
    )
    cover_image.purge_later if cover_image.attached?
    self.cover_image_upload = nil
  end

  def sanitized_upload_filename(file)
    basename = File.basename(file.original_filename.to_s).gsub(/[^a-zA-Z0-9_.\-]/, "_")
    basename.match?(/[a-zA-Z0-9]/) ? basename : "edition-#{id}"
  end

  def illustrations_for_cover_selection
    if association(:illustrations).loaded?
      illustrations
    else
      illustrations.includes(:image_attachment).order(:id)
    end
  end

  def cover_related_priority(illustration)
    page_marker = illustration.page_number.to_s
    return 0 if page_marker.match?(/dust jacket/i)
    return 1 if page_marker.match?(/cover|wrapper/i)

    2
  end

  def publication_date_parts
    @publication_date_parts ||= begin
      raw_value = publication_date.to_s.strip
      if raw_value.blank? || UNKNOWN_PUBLICATION_DATES.any? { |value| raw_value.casecmp?(value) }
        {}
      else
        normalized_value = raw_value.sub(/\A(?:circa|c)\.?\s*/i, "").strip
        parsed_parts = Date._parse(normalized_value, false)

        parsed_year = parsed_parts[:year]
        year = parsed_year || extract_publication_year(normalized_value)
        month = parsed_year ? normalize_publication_part(parsed_parts[:mon], 1..12) : nil
        day = parsed_year ? normalize_publication_part(parsed_parts[:mday], 1..31) : nil

        { year:, mon: month, mday: day }.compact
      end
    rescue ArgumentError
      {}
    end
  end

  def generated_placeholder?
    name == GENERATED_PLACEHOLDER_NAME &&
      publication_date == "Unknown" &&
      publisher == "Unknown" &&
      publication_city.blank? &&
      source.blank? &&
      long_name.blank? &&
      cover_url.blank? &&
      cover_thumbnail_url.blank? &&
      image_file_name.blank? &&
      illustrations.empty? &&
      blog_posts.empty?
  end

  def paperclip_cover_url(style:)
    build_legacy_s3_url("editions", image_file_name, image_updated_at, style)
  end

  def build_legacy_s3_url(collection, filename, updated_at, style)
    return if filename.blank?

    url = "#{LEGACY_S3_ROOT}/#{collection}/images/#{legacy_id_partition}/#{style}/#{filename}"
    updated_at.present? ? "#{url}?#{updated_at.to_i}" : url
  end

  def legacy_id_partition
    "000/000/#{id}"
  end

  def absolute_cover_reference?(value)
    value.to_s.match?(%r{\Ahttps?://}i)
  end

  def extract_publication_year(value)
    value.to_s[/\b(1\d{3}|20\d{2})\b/, 1]&.to_i
  end

  def normalize_publication_part(value, range)
    integer_value = value.to_i
    return unless integer_value.in?(range)

    integer_value
  end
end
