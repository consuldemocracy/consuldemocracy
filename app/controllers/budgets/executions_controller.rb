module Budgets
  class ExecutionsController < ApplicationController
    PER_PAGE = 10

    before_action :load_budget

    authorize_resource :budget

    def show
      authorize! :read_executions, @budget
      @statuses = Milestone::Status.all
      investments = filtered_investments
      @heading_counts = investments.group(:heading_id).count
      @heading_pages = first_page_by_heading
      @investments = investments.in_order_of(:heading_id, @heading_pages.keys.map(&:id)).order(:id)
                                .page(params[:page]).per(PER_PAGE)
                                .preload(:author, :translations, :image, heading: :translations)
    end

    private

      def filtered_investments
        winners = @budget.investments.winners
        winners = winners.with_milestone_status_id(params[:status]) if params[:status].present?
        winners = winners.tagged_with(params[:milestone_tag]) if params[:milestone_tag].present?

        # A project with several milestones or translations still takes one place on the page.
        @budget.investments.where(id: winners.joins(milestones: :translations).select(:id))
      end

      def first_page_by_heading
        headings = @budget.headings.where(id: @heading_counts.keys).preload(:translations)
        offset = 0
        headings.sort_by { |heading| [heading.name, heading.id] }.to_h do |heading|
          page = offset / PER_PAGE + 1
          offset += @heading_counts.fetch(heading.id)
          [heading, page]
        end
      end

      def load_budget
        @budget = Budget.find_by_slug_or_id params[:budget_id]
      end
  end
end
