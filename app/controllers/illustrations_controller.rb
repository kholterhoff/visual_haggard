class IllustrationsController < ApplicationController
  include RelatedIllustrations

  def index
    scope = Illustration.browseable
                        .includes(:illustrator, { edition: :novel }, { image_attachment: :blob })
                        .order(:id)
    scope = scope.where(edition_id: params[:edition_id]) if params[:edition_id].present?
    @illustrations = scope
  end

  def covers
    @illustrations = Illustration.browseable
                                 .covers_and_jackets
                                 .includes(:illustrator, { edition: :novel }, { image_attachment: :blob })
                                 .to_a
                                 .sort_by { |illustration| [illustration.edition.publication_sort_key, illustration.id] }
  end

  def show
    @illustration = Illustration.browseable
                                .includes(:illustrator, :original_illustration, { edition: :novel }, { image_attachment: :blob })
                                .find(params[:id])
    load_related_illustrations(@illustration)
  end
end
