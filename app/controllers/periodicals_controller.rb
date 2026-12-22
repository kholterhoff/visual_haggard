class PeriodicalsController < ApplicationController
  def index
    @periodicals = Periodical.all
  end

  def show
    @periodical = Periodical.find(params[:id])
  end
end
