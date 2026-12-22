class Budgets::Executions::FiltersComponent < ApplicationComponent
  attr_reader :budget, :statuses

  def initialize(budget, statuses)
    @budget = budget
    @statuses = statuses
  end

  def options_for_milestone_tags
    # Offer milestone tags only, but count matches across contexts just like tagged_with.
    winners = budget.investments.winners
    tag_ids = winners.joins(:milestone_tags).select("tags.id")
    counts = winners.joins(:base_tags).where(tags: { id: tag_ids }).group("tags.name").distinct.count(:id)

    counts.sort.map do |tag, count|
      ["#{tag} (#{count})", tag]
    end
  end

  private

    def status_label(status)
      "#{status.name} (#{status_counts.fetch(status.id, 0)})"
    end

    def status_counts
      @status_counts ||= budget.investments.winners.latest_status_milestones.group(:status_id).count
    end
end
