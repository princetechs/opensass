class PagesController < ApplicationController
  skip_before_action :authenticate_user!, only: [ :home, :privacy, :terms, :refund ], raise: false

  def home
    if user_signed_in?
      redirect_to dashboard_path
    end
  end

  def privacy; end
  def terms; end
  def refund; end
end
