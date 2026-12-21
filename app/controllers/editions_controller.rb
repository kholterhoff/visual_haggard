class EditionsController < ApplicationController
  include RelatedIllustrations

  def index
    @editions = Edition.publicly_visible
                      .preload(:novel, :blog_posts, { cover_image_attachment: :blob }, { illustrations: { image_attachment: :blob } })
                      .to_a
                      .sort_by { |edition| [edition.novel.name.downcase, edition.publication_sort_key] }
  end

  def show
    @edition = Edition.publicly_visible
                      .preload(:novel, :blog_posts, { cover_image_attachment: :blob }, { illustrations: [:illustrator, { image_attachment: :blob }] })
                      .find(params[:id])
    # An edition with one illustration shows that image's versions on its own page.
    if @edition.illustrations.one?
      @sole_illustration = @edition.illustrations.first
      load_related_illustrations(@sole_illustration)
    end
  end
end
