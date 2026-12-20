class EngraversController < ApplicationController
  def index
    @engravers = Engraver.publicly_visible.includes(:illustrations).order(:name).to_a
    @engravers_by_kind = @engravers.group_by(&:kind)
  end

  def show
    @engraver = Engraver.publicly_visible.find(params[:id])
    @illustration_groups = @engraver.illustrations
                                    .browseable
                                    .includes(:illustrator, image_attachment: :blob, edition: :novel)
                                    .to_a
                                    .group_by(&:novel)
                                    .sort_by { |novel, _| novel.directory_sort_key }
                                    .map do |novel, illustrations|
      sorted = illustrations.sort_by { |i| [i.edition.publication_sort_key, i.edition.id, i.page_sort_key] }
      { novel:, anchor_id: "engraver-work-novel-#{novel.id}", illustrations: sorted }
    end
  end
end
