# Loads the original artwork, variant images and same-scene plates shown beneath
# an illustration, on its own page and on the page of an edition it is alone in.
module RelatedIllustrations
  extend ActiveSupport::Concern

  private

  def load_related_illustrations(illustration)
    scope = Illustration.browseable
                        .includes(:illustrator, { edition: :novel }, { image_attachment: :blob })
    @original_illustration = illustration.original_illustration
    @identical_illustrations = if Illustration.identical_image_group_supported?
      sort_related_illustrations(illustration, illustration.other_identical_illustrations(scope))
    else
      []
    end
    @same_moment_illustrations = if Illustration.text_moment_group_supported?
      sort_related_illustrations(illustration, illustration.other_text_moment_illustrations(scope)) - @identical_illustrations
    else
      []
    end
  end

  def sort_related_illustrations(illustration, related)
    related.to_a.sort_by do |other|
      [
        other.novel == illustration.novel ? 0 : 1,
        other.novel.directory_sort_key,
        other.edition.publication_sort_key,
        other.id
      ]
    end
  end
end
