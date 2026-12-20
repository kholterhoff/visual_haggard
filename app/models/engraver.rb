# The engraver or process house that made an illustration's printing surface,
# credited beneath the illustrator who drew the design.
class Engraver < ApplicationRecord
  KINDS = {
    "person" => "Engraver",
    "firm" => "Engraving firm",
    "unidentified" => "Unidentified mark"
  }.freeze
  STRING_MAXIMUM = 255
  BIO_MAXIMUM = 100_000

  # The illustrator record for someone who both drew and engraved.
  belongs_to :illustrator, optional: true
  has_many :illustrations, dependent: :nullify

  validates :name, presence: true, uniqueness: true, length: { maximum: STRING_MAXIMUM }
  validates :kind, inclusion: { in: KINDS.keys }
  validates :bio, length: { maximum: BIO_MAXIMUM }, allow_blank: true

  scope :publicly_visible, -> { where(id: Illustration.browseable.select(:engraver_id)) }

  def self.ransackable_attributes(_auth_object = nil)
    %w[bio created_at id illustrator_id kind name updated_at]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[illustrations illustrator]
  end

  def kind_label
    KINDS.fetch(kind)
  end

  def representative_image_source
    illustrations.browseable.order(:id).each do |illustration|
      source = illustration.display_image_source(style: :original)
      return source if source.present?
    end
    nil
  end
end
