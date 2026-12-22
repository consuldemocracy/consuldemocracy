class Budgets::Executions::InvestmentsComponent < ApplicationComponent
  attr_reader :investments_by_heading, :heading_counts

  def initialize(investments, heading_counts)
    @investments_by_heading = investments.group_by(&:heading)
    @heading_counts = heading_counts
  end
end
