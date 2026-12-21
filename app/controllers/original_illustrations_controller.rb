class OriginalIllustrationsController < ApplicationController
  def index
    @original_illustrations = OriginalIllustration.includes(:illustrator, :novel)
                                                  .sort_by { |original| [original.novel.directory_sort_key, original.id] }
  end

  def show
    @original_illustration = OriginalIllustration.includes(:novel).find(params[:id])
    @printed_illustrations = @original_illustration.illustrations
                                                   .browseable
                                                   .includes(:illustrator, { edition: :novel }, { image_attachment: :blob })
                                                   .to_a
                                                   .sort_by { |ill| [ill.edition.publication_sort_key, ill.id] }
  end
end
